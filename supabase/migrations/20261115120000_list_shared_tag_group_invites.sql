-- Read-only invite status visibility for shared-tag groups (proposal item 2 backend).
--
-- The group owner needs to see whether each issued invite link is still
-- valid, expired, revoked, or already accepted. The data already lives in
-- public.shared_tag_group_invites, so this adds a read-only RPC without any
-- table or schema change. Following the hardening convention
-- (20260731090000), group invite administration stays owner-only, and
-- token / token_hash fields must never appear in the response payload.

create or replace function public.list_shared_tag_group_invites(p_group_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
    caller uuid := auth.uid();
begin
    if caller is null then
        raise exception 'auth_required';
    end if;

    perform private.require_unrestricted_app_user(caller);
    perform private.require_group_role(p_group_id, caller, array['owner']);

    return coalesce(
        (
            select jsonb_agg(
                jsonb_build_object(
                    'group_id', invite.group_id,
                    'role', invite.role,
                    'created_at', invite.created_at,
                    'expires_at', invite.expires_at,
                    'revoked_at', invite.revoked_at,
                    'claimed_at', invite.claimed_at,
                    'status', case
                        when invite.revoked_at is not null then 'revoked'
                        when invite.claimed_at is not null then 'used'
                        when invite.expires_at <= now() then 'expired'
                        else 'valid'
                    end
                )
                order by invite.created_at desc
            )
            from public.shared_tag_group_invites invite
            where invite.group_id = p_group_id
        ),
        '[]'::jsonb
    );
end;
$$;

revoke all on function public.list_shared_tag_group_invites(uuid) from public, anon;
grant execute on function public.list_shared_tag_group_invites(uuid) to authenticated;
