"""Cross-check the synthetic support preset from screens.sh --vision-test."""
import io
import json
from pathlib import Path
import subprocess
import sys
import tempfile

from PIL import Image, ImageChops
from workflow import Agent

cli, server, qa = (Path(x).resolve(strict=True) for x in sys.argv[1:])
command = "遮住邮箱和路径，保留错误码"
sample = (qa / "support.png").read_bytes()
before = Image.open(io.BytesIO(sample)).convert("RGB")
assert before.size == (1248, 476)


def verify(path):
    with Image.open(path) as image:
        after = image.convert("RGB")
    assert before.size == after.size
    # All ink in the last two rows must be blacked out. Check every pixel
    # in their ink bounds, plus the full retained row and header.
    assert not ImageChops.difference(before, after).crop((0, 0, 1248, 180)).getbbox()
    for top in (206, 300):
        row = before.crop((0, top, 1248, top + 58))
        bounds = ImageChops.invert(row).getbbox()
        assert bounds and bounds[2] - bounds[0] > 300
        assert not after.crop((0, top, 1248, top + 58)).crop(bounds).getbbox()


verify(qa / "support-preset.png")
verify(qa / "support-output.png")
print("PASS desktop preset and keep menu, retained header and code, two black regions")
with tempfile.TemporaryDirectory() as directory:
    root = Path(directory)
    inbox, out = root / "INBOX_MARKER", root / "OUTBOX_MARKER"
    inbox.mkdir()
    out.mkdir()
    original = inbox / "PRIVATE_TICKET.png"
    original.write_bytes(sample)

    def check(text):
        for marker in (directory, "PRIVATE_TICKET", "INBOX_MARKER", "OUTBOX_MARKER",
                       "help@", "example.org", "Q3-test", "Reports", "E407", "同步失败",
                       "DO_NOT_ECHO"):
            assert marker.casefold() not in text.casefold(), "receipt or log contains marker"

    def run(code, **kwargs):
        response = subprocess.run([cli], input=json.dumps(dict(inputs=[str(original)], **kwargs)),
                                  capture_output=True, text=True, timeout=90)
        check(response.stderr)
        data = json.loads(response.stdout)
        check(json.dumps(data, ensure_ascii=False))
        assert response.returncode == code
        return data

    dest = root / "cli"
    receipt = run(0, instruction=command, output=str(dest))
    assert receipt["requires_review"] and receipt["saved"] == 1
    verify(dest / receipt["results"][0]["file"])
    assert run(1, instruction=command, keep=["版本"])["error"] == "bad_keep"
    assert run(1, instruction="DO_NOT_ECHO")["error"] == "bad_instruction"
    assert run(2, instruction="遮住邮箱", keep=["版本"])["results"][0]["state"] == "keep_missing"
    print("PASS CLI copy, conflicting and missing labels, invalid input")
    trace = io.StringIO()
    with subprocess.Popen([server, "--inbox", inbox, "--outbox", out], stdin=subprocess.PIPE,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE) as proc:
        try:
            agent = Agent(proc, trace)
            # Capture responses only. The client already knows its own request.
            job = agent.call("submit", instruction="遮住邮箱和路径", keep=["错误码"])["job"]
            done = agent.finish(job)
            assert done["state"] == "ready" and done["requires_review"]
            result = agent.call("save", job=job)
            verify(out / result["folder"] / "partif-0001.png")
            agent.call("clear", job=job)
            assert "error" in agent.call("submit", instruction="DO_NOT_ECHO")
            (inbox / "DO_NOT_ECHO.png").write_bytes(b"not an image")
            args = dict(instruction=command, selection="batch")
            job = agent.call("submit", **args)["job"]
            assert agent.call("clear", job=job)["state"] == "cleared"
            assert "error" in agent.call("save", job=job)
            job = agent.call("submit", **args)["job"]
            assert agent.finish(job)["state"] == "partial"
            assert agent.call("save", job=job)["error"] == "partial_requires_explicit_permission"
            agent.call("clear", job=job)
            assert len(list(out.iterdir())) == 1
        finally:
            proc.stdin.close()
            proc.wait(timeout=30)
        assert proc.returncode == 0
        check(proc.stderr.read().decode(errors="replace"))
        for line in trace.getvalue().splitlines():
            check(json.dumps(json.loads(line)[1], ensure_ascii=False))
    assert original.read_bytes() == sample
    print("PASS MCP copy, error, clear, stale job, partial batch, receipt and stderr markers")
