\set ON_ERROR_STOP on

create schema if not exists extensions;
create extension if not exists pgtap with schema extensions;
select extensions.plan(1);

create or replace function pg_temp.assert_rpc_error(
    p_user_id uuid,
    p_label text,
    p_sql text,
    p_expected text
)
returns void
language plpgsql
as $$
declare
    ignored jsonb;
begin
    perform set_config('request.jwt.claim.sub', p_user_id::text, true);

    begin
        execute p_sql into ignored;
    exception
        when others then
            if position(p_expected in sqlerrm) = 0 then
                raise exception '% expected %, got %', p_label, p_expected, sqlerrm;
            end if;
            return;
    end;

    raise exception '% unexpectedly succeeded', p_label;
end;
$$;

create or replace function pg_temp.assert_restricted_rpc(
    p_user_id uuid,
    p_status text,
    p_label text,
    p_sql text
)
returns void
language plpgsql
as $$
declare
    ignored jsonb;
begin
    update public.user_profiles
    set account_status = p_status
    where user_id = p_user_id;

    perform set_config('request.jwt.claim.sub', p_user_id::text, true);

    begin
        execute p_sql into ignored;
    exception
        when others then
            if position('account_restricted' in sqlerrm) = 0 then
                raise exception '% expected account_restricted, got %', p_label, sqlerrm;
            end if;
            return;
    end;

    raise exception '% unexpectedly succeeded for % account', p_label, p_status;
end;
$$;

do $$
<<test_block>>
declare
    owner_id uuid := gen_random_uuid();
    editor_id uuid := gen_random_uuid();
    viewer_id uuid := gen_random_uuid();
    outsider_id uuid := gen_random_uuid();
    other_owner_id uuid := gen_random_uuid();
    suspended_id uuid := gen_random_uuid();
    banned_id uuid := gen_random_uuid();
    group_id uuid;
    other_group_id uuid;
    other_owner_group_id uuid;
    deleted_group_id uuid;
    invites jsonb;
    revoked_row jsonb;
    used_row jsonb;
    expired_row jsonb;
    valid_row jsonb;
begin
    insert into auth.users (id)
    values
        (owner_id),
        (editor_id),
        (viewer_id),
        (outsider_id),
        (other_owner_id),
        (suspended_id),
        (banned_id)
    on conflict (id) do nothing;

    insert into public.user_profiles (user_id, account_status)
    values
        (owner_id, 'active'),
        (editor_id, 'active'),
        (viewer_id, 'active'),
        (outsider_id, 'active'),
        (other_owner_id, 'active'),
        (suspended_id, 'active'),
        (banned_id, 'active')
    on conflict (user_id) do update
    set account_status = excluded.account_status;

    perform set_config('request.jwt.claim.sub', owner_id::text, true);
    group_id := (public.create_shared_tag_group('Invite status group') ->> 'group_id')::uuid;

    insert into public.shared_tag_group_members (group_id, user_id, role, status)
    values
        (group_id, editor_id, 'editor', 'active'),
        (group_id, viewer_id, 'viewer', 'active');

    -- Seed one invite directly; only its hash reaches storage.
    insert into public.shared_tag_group_invites (
        token_hash, group_id, role, created_by, created_at, expires_at
    )
    values
        (encode(gen_random_bytes(32), 'hex'), group_id, 'editor', owner_id, now() - interval '1 minute', now() + interval '7 days');

    -- Owner can read the invite statuses of their own group.
    invites := public.list_shared_tag_group_invites(group_id);
    if invites is null or jsonb_typeof(invites) <> 'array' then
        raise exception 'owner invite listing did not return a json array';
    end if;
    if (select jsonb_array_length(invites)) <> 1 then
        raise exception 'owner invite listing returned % rows, expected 1', jsonb_array_length(invites);
    end if;
    if (invites -> 0 ->> 'group_id')::uuid <> group_id then
        raise exception 'owner invite listing returned the wrong group';
    end if;
    if (invites -> 0 ->> 'status') <> 'valid' then
        raise exception 'fresh invite should be valid, got %', invites -> 0 ->> 'status';
    end if;
    if invites -> 0 ? 'token' or invites -> 0 ? 'token_hash' or invites -> 0 ? 'invite_token' then
        raise exception 'owner invite listing leaked an invite token field';
    end if;
    if invites -> 0 ->> 'expires_at' is null then
        raise exception 'owner invite listing omitted expires_at';
    end if;

    -- Empty groups return an empty array instead of null.
    other_group_id := (public.create_shared_tag_group('Empty invite group') ->> 'group_id')::uuid;
    invites := public.list_shared_tag_group_invites(other_group_id);
    if invites is null or jsonb_typeof(invites) <> 'array' or (select jsonb_array_length(invites)) <> 0 then
        raise exception 'group without invites should return an empty array';
    end if;

    -- Editors, viewers, outsiders, and owners of other groups are rejected.
    perform pg_temp.assert_rpc_error(
        editor_id,
        'editor cannot list invites',
        format('select public.list_shared_tag_group_invites(%L::uuid)', group_id),
        'forbidden'
    );
    perform pg_temp.assert_rpc_error(
        viewer_id,
        'viewer cannot list invites',
        format('select public.list_shared_tag_group_invites(%L::uuid)', group_id),
        'forbidden'
    );
    perform pg_temp.assert_rpc_error(
        outsider_id,
        'outsider cannot list invites',
        format('select public.list_shared_tag_group_invites(%L::uuid)', group_id),
        'forbidden'
    );

    perform set_config('request.jwt.claim.sub', other_owner_id::text, true);
    other_owner_group_id := (public.create_shared_tag_group('Other owner group') ->> 'group_id')::uuid;
    perform pg_temp.assert_rpc_error(
        other_owner_id,
        'owner of another group cannot list invites',
        format('select public.list_shared_tag_group_invites(%L::uuid)', group_id),
        'forbidden'
    );
    if (select jsonb_array_length(public.list_shared_tag_group_invites(other_owner_group_id))) <> 0 then
        raise exception 'other owner should see their own empty group';
    end if;

    -- Restricted accounts fail closed before role checks.
    perform pg_temp.assert_restricted_rpc(
        suspended_id,
        'suspended',
        'list invites',
        format('select public.list_shared_tag_group_invites(%L::uuid)', group_id)
    );
    perform pg_temp.assert_restricted_rpc(
        banned_id,
        'banned',
        'list invites',
        format('select public.list_shared_tag_group_invites(%L::uuid)', group_id)
    );

    update public.user_profiles
    set account_status = 'active'
    where user_id in (suspended_id, banned_id);

    -- Anonymous callers are rejected.
    perform set_config('request.jwt.claim.sub', '', true);
    begin
        invites := public.list_shared_tag_group_invites(group_id);
        raise exception 'anonymous invite listing unexpectedly succeeded';
    exception
        when others then
            if position('auth_required' in sqlerrm) = 0 then
                raise exception 'anonymous invite listing expected auth_required, got %', sqlerrm;
            end if;
    end;

    -- Deleted groups expose no invite statuses even to their owner.
    perform set_config('request.jwt.claim.sub', owner_id::text, true);
    deleted_group_id := (public.create_shared_tag_group('Group to delete for invites') ->> 'group_id')::uuid;
    insert into public.shared_tag_group_invites (
        token_hash, group_id, role, created_by, expires_at
    )
    values
        (encode(gen_random_bytes(32), 'hex'), deleted_group_id, 'viewer', owner_id, now() + interval '7 days');
    perform public.delete_shared_tag_group(deleted_group_id);
    begin
        invites := public.list_shared_tag_group_invites(deleted_group_id);
        raise exception 'deleted group invite listing unexpectedly succeeded';
    exception
        when others then
            if position('forbidden' in sqlerrm) = 0 then
                raise exception 'deleted group invite listing expected forbidden, got %', sqlerrm;
            end if;
    end;

    -- Status derivation: revoked > used > expired > valid.
    insert into public.shared_tag_group_invites (
        token_hash, group_id, role, created_by, created_at, expires_at, revoked_at
    )
    values
        (encode(gen_random_bytes(32), 'hex'), group_id, 'editor', owner_id, now() - interval '3 days', now() + interval '4 days', now() - interval '1 day');

    insert into public.shared_tag_group_invites (
        token_hash, group_id, role, created_by, created_at, expires_at, claimed_at
    )
    values
        (encode(gen_random_bytes(32), 'hex'), group_id, 'viewer', owner_id, now() - interval '2 days', now() + interval '5 days', now() - interval '6 hours');

    insert into public.shared_tag_group_invites (
        token_hash, group_id, role, created_by, created_at, expires_at
    )
    values
        (encode(gen_random_bytes(32), 'hex'), group_id, 'editor', owner_id, now() - interval '9 days', now() - interval '2 days');

    invites := public.list_shared_tag_group_invites(group_id);
    if (select jsonb_array_length(invites)) <> 4 then
        raise exception 'status derivation listing returned % rows, expected 4', jsonb_array_length(invites);
    end if;

    select elem into revoked_row
    from jsonb_array_elements(invites) elem
    where elem ->> 'status' = 'revoked';
    select elem into used_row
    from jsonb_array_elements(invites) elem
    where elem ->> 'status' = 'used';
    select elem into expired_row
    from jsonb_array_elements(invites) elem
    where elem ->> 'status' = 'expired';
    select elem into valid_row
    from jsonb_array_elements(invites) elem
    where elem ->> 'status' = 'valid';

    if revoked_row is null or used_row is null or expired_row is null or valid_row is null then
        raise exception 'status derivation did not cover revoked/used/expired/valid';
    end if;

    if revoked_row ->> 'revoked_at' is null then
        raise exception 'revoked invite must expose revoked_at';
    end if;
    if used_row ->> 'claimed_at' is null then
        raise exception 'used invite must expose claimed_at';
    end if;
    if valid_row ->> 'revoked_at' is not null or valid_row ->> 'claimed_at' is not null then
        raise exception 'fresh invite must not expose revoked_at or claimed_at';
    end if;

    -- No row may ever contain a token-like field, and the listed group's rows
    -- never spill into another group.
    if exists (
        select 1
        from jsonb_array_elements(invites) elem
        where elem ? 'token'
           or elem ? 'token_hash'
           or elem ? 'invite_token'
    ) then
        raise exception 'invite listing leaked a token field in status rows';
    end if;
    if exists (
        select 1
        from jsonb_array_elements(invites) elem
        where (elem ->> 'group_id')::uuid <> test_block.group_id
    ) then
        raise exception 'invite listing returned rows from a different group';
    end if;
end;
$$;

select extensions.pass('shared tag group invite status rpc validation');
select * from extensions.finish();
