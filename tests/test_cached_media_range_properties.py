"""Data integrity for the ordinary local cache handler; no external media request."""
from contextlib import closing
from http.client import HTTPConnection
import json
from pathlib import Path
import sys
from tempfile import TemporaryDirectory
from threading import Thread
import unittest

sys.path.insert(0, str(Path.cwd() / "scripts"))
import media_resolver_backend as backend


class CachedMediaRangeProperties(unittest.TestCase):
    @staticmethod
    def measure():
        total = 0
        failed = 0
        first_failure = None
        class QuietHandler(backend.Handler):
            def log_message(self, *args):
                pass
        with TemporaryDirectory() as folder:
            cache = Path(folder)
            QuietHandler.resolver = backend.MediaResolver(cache, "http://127.0.0.1")
            with backend.ThreadingHTTPServer(("127.0.0.1", 0), QuietHandler) as server:
                worker = Thread(target=server.serve_forever, daemon=True)
                worker.start()
                try:
                    for size in (1, 7, 17):
                        payload = bytes(range(size))
                        (cache / "sample.mp4").write_bytes(payload)
                        for first in range(size):
                            for last in range(first, size):
                                with closing(HTTPConnection("127.0.0.1", server.server_port, timeout=4)) as client:
                                    client.request("GET", "/files/sample.mp4", headers={"Range": f"bytes={first}-{last}"})
                                    response = client.getresponse()
                                    data = response.read()
                                    actual = (response.status, data, response.getheader("Content-Range"))
                                total += 1
                                expected = (206, payload[first:last+1], f"bytes {first}-{last}/{size}")
                                if actual != expected:
                                    failed += 1
                                    if first_failure is None:
                                        first_failure = {"size":size, "first":first, "last":last,
                                                         "expected_status":206, "actual_status":actual[0],
                                                         "response_size":len(data)}
                finally:
                    server.shutdown()
                    worker.join(5)
        return {"cases":total,"counterexamples":failed,"example":first_failure,
                "status":"PROPERTY_FAIL" if failed else "PASS"}

    def test_cached_intervals_match_the_source_bytes(self):
        result = self.measure()
        self.assertEqual(result["cases"], 182)
        self.assertEqual(result["counterexamples"], 0, result["example"])


if __name__ == "__main__":
    result = CachedMediaRangeProperties.measure()
    print(json.dumps(result))
    sys.exit(int(result["status"] != "PASS"))
