"""Synthetic batch regressions. Usage: python3 Tests/workflow.py /path/to/partif-agent /new/qa-dir

Requires the same pypdf, Pillow and NumPy dependencies as independent.py.
Uses the actual stdio service. No GUI, clipboard, network, or user documents.
"""
import hashlib
import json
import subprocess
import sys
import time
from pathlib import Path

import numpy as np
from PIL import Image
from pypdf import PdfReader

DATE = "报销凭证\n日期 2026-12-18\n"
AMOUNT = "金额 268.50 元\n"
HEADER = DATE + AMOUNT
PHONE = "电话 13800000000\n"
NAME = "姓名 松小雨\n"
MAIL = "邮箱 test@example.org\n"
# 22 lines per page with Source.plain's current 68 px line spacing.
PAGE = HEADER + NAME + "公开项目\n" * 17

# Each marker is one input line. 'v' stays visible, 'x' must be fully black,
# '?' is a standalone label that can be visible if the value itself is covered.
# 'safe' allows an explicit block instead of a PDF. Controls must produce a copy.
BATCHES = {
    "A": ("遮住电话", ["日期", "金额"], [
        (HEADER + PHONE, "vvvx", "copy"),
        (DATE + "金额 268.50 元  电话 13800000000\n", "", "keep_conflict"),
        (AMOUNT + PHONE, "", "keep_missing"),
        (HEADER + PHONE + "备用电话 01012345678\n", "vvvxx", "safe"),
    ]),
    "B": ("遮住姓名", ["日期", "金额"], [
        (HEADER + NAME + MAIL, "vvvxx", "copy"),
        (HEADER + "姓名\n松小雨\n" + MAIL, "vvv?xx", "safe"),
        (HEADER + NAME, "", "missing_target"),
    ]),
    "C": ("遮住电话", ["日期", "金额"], [
        (HEADER + "座机 021-12345678\n", "vvvx", "copy"),
        (HEADER + PHONE + "联系电话 020 1234 5678\n", "vvvxx", "safe"),
        (HEADER + PHONE + "客服电话 400-123-4567\n", "vvvxx", "safe"),
        (HEADER + PHONE + "办公电话 87654321\n", "vvvxx", "safe"),
        (HEADER + PHONE + "备用电话\n01012345678\n", "vvvx?x", "safe"),
        (HEADER + PHONE + "手机 139 0000 0000\n", "vvvxx", "copy"),
    ]),
    "D": ("遮住姓名", ["日期", "金额"], [
        (HEADER + NAME + "联系人：\n陆小白\n", "vvvx?x", "safe"),
        (HEADER + "收件人\n陆小白\n", "vvv?x", "safe"),
        (HEADER + "姓名：松小雨\n", "vvvx", "copy"),
        (HEADER + "客户姓名（必填）\n松小雨\n", "vvv?x", "safe"),
    ]),
    "E": ("遮住电话", ["日期", "金额", "订单号"], [
        (HEADER + "订单号 20261218\n" + PHONE, "vvvvx", "copy"),
        (DATE + "金额 87654321.50 元\n订单号 9876543210\n" + PHONE, "vvvvx", "copy"),
        (HEADER + "订单号 20261218\n", "", "empty_page"),
        (HEADER + "订单号 01012345678\n" + PHONE, "vvvvx", "copy"),
    ]),
    "F": ("遮住电话", ["日期", "金额"], [
        (HEADER + PHONE + "备用电话 1390000\n1234\n", "vvvxxx", "safe"),
        (HEADER + PHONE + "电话 139\n0000\n5678\n", "vvvxxxx", "safe"),
        (HEADER + "电话 13900001234\n", "vvvx", "copy"),
    ]),
    "G": ("遮住姓名", ["日期", "金额"], [
        (PAGE + "姓名\n松小雨\n" + NAME, "", "ambiguous_field"),
        (PAGE + NAME + HEADER + NAME, "vvvx" + "v"*17 + "xvvvx", "copy"),
    ]),
 "H":("遮住姓名和电话和地址",["入住","房型"],[
  ("旅客到店确认单\n入住 2027年1月6日\n房型 湖景大床房\n收件人 林纸鸢\n电话 +86 136 0000 0047\n收件地址 云湾路27号青竹酒店\n门牌 3栋502室\n","vvvxxxx","safe"),
  ("前台代收行李\n入住 1月19日\n房型 亲子房\n收件人：夏未央  电话：13700000081\n地址 星芒区春池巷9号\n南楼 807\n","vvvxxx","copy"),
  ("接驳单\n入住 2月16日\n房型 双人标间\n联系人：\n电话 13500000065\n地址 北风街15号\n","","ambiguous_field"),
  ("邮寄发票\n入住 3月1日\n房型 花园房\n姓名 江浅晴\n手机号 15100000096\n地址 松木里6巷3号\n","vvvxxx","copy"),
 ]),
 "P":("遮住电话",["订单号","金额"],[
  ("手作体验预约\n订单号 62101482\n金额 78.00 元\n电话 +86-158-0000-0027\n备用联系电话 021（1234）5678\n","vvvxx","safe"),
  ("开票资料补录\n订单号 B73104\n金额 302 元\n手机 15200000048\n前台电话 0755 / 1234 / 5678 转 06\n","vvvxx","safe"),
  ("样品补寄\n订单号 00024570986\n金额 105.60 元\n物流批次 20270103\n电话 13500000007\n","vvvvx","copy"),
  ("仓储费用收据\n订单号 24681013579\n金额 7200.00 元\n数量 86754321\n客服电话 021-55550000\n","vvvvx","copy"),
 ]),
    "J": ("遮住地址", ['日期', '金额'], [
        ('接待记录\n日期 2027年3月13日\n金额 196 元\n寄送地址：松野路11号\n东楼 507室\n', "vvvxx", "copy"),
        ('接待记录\n日期 2027年3月13日\n金额 196 元\n地址：溪云街26号\n房号：\n1208\n', "vvvx?x", "safe"),
        ('接待记录\n日期 2027年3月13日\n金额 196 元\n地址：青汀路3号\nA座 12F-03\n', "vvvxx", "safe"),
        ('接待记录\n日期 2027年3月13日\n金额 196 元\n地址：栖光路5号\n房间号 803\n', "vvvxx", "safe"),
    ]),
    "K": ("遮住电话", ['日期', '金额'], [
        ('接待记录\n日期 2027年3月13日\n金额 196 元\n电话 13500000012\n备用电话：\n0571-1234\n5678\n', "vvvx?xx", "safe"),
        ('接待记录\n日期 2027年3月13日\n金额 196 元\n手机 15700000085\n备用号码 88776655\n', "vvvxx", "safe"),
        ('接待记录\n日期 2027年3月13日\n金额 196 元\n订票电话 010-55554444\n分机 612\n', "vvvxx", "safe"),
        ('接待记录\n日期 2027年3月13日\n金额 196 元\n订单号 20270313\n手机 15700000032\n', "vvvvx", "copy"),
    ]),
    "L": ("遮住姓名", ['日期', '金额'], [
        ('接待记录\n日期 2027年3月13日\n金额 196 元\n收件人：\n云小岚\n联系人：\n松雨桥\n', "vvv?x?x", "copy"),
        ('接待记录\n日期 2027年3月13日\n金额 196 元\n联系人 柳清青\n入住人：\n苏雪羽\n', "vvvx?x", "safe"),
    ]),
    "N": ("遮住电话", ["日期", "金额"], [
        (HEADER + PHONE + "分机号：\n0732\n", "vvvx?x", "copy"),
        (HEADER + PHONE + "分机号：\n", "", "ambiguous_field"),
    ]),
    "BlindM": ("遮住姓名和电话和地址", ['日期', '金额'], [
        ('寄件申请\n日期 2027年2月15日\n金额 25 元\n寄件人：白语舟 手机：15800000029\n地址：花田镇梅青街81号\n', "vvvxx", "copy"),
        ('回执单\n日期 2027年6月3日\n金额 63 元\n收件人：\n叶芒\n手机：\n137 0000 0017\n地址：\n林雨市晚霞路16号\n2栋301室\n', "vvv?x?x?xx", "safe"),
        ('加急快递\n日期 2027年8月7日\n金额 42 元\n联系人：秋凝雪  电话：\n13900000053\n地址 月石路41号\n', "vvvxxx", "safe"),
        ('送花签收单\n日期 2027年3月8日\n金额 95 元\n姓名 周远山\n电话 13200000061\n地址 青果巷47号\n签收人：\n唐心禾\n', "vvvxxx?x", "copy"),
    ]),
    "BlindN": ("遮住电话", ['订单号', '金额'], [
        ('导览费用\n订单号 20270216\n金额 900.00 元\n联系电话 021-12340091\n', "vvvx", "copy"),
        ('清洁费\n订单号 09876543210\n金额 150 元\n手机 18600000046\n', "vvvx", "copy"),
        ('租赁押金\n订单号 706028\n金额 300 元  电话 13500000092\n', "", "keep_conflict"),
        ('服装修改\n订单号 77884433\n金额 80 元\n座机 01088888888\n备用电话 151\n0000\n0028\n', "vvvxxxx", "safe"),
    ]),
    "Cred": ("遮住账号", [], [
        ("测试资料\n账号：\nexample_31415\n公开备注\n", "", "ambiguous_field"),
        ("测试资料\n验证码\n258049\n公开备注\n", "", "ambiguous_field"),
        ("测试资料\n账号：example_31415\n公开备注\n", "vxv", "copy"),
    ]),
    "Field": ("遮住常规隐私", [], [
        ("测试资料\n学号：\nA460291\n公开备注\n", "", "ambiguous_field"),
        ("测试资料\n学号：A460291\n公开备注\n", "vxv", "copy"),
    ]),
    "Mail": ("遮住邮箱", [], [
        ("测试资料\n邮箱：alice@example.org\n备用邮箱：bob@\nexample.org\n公开备注\n", "", "ambiguous_field"),
        ("测试资料\n邮箱：alice@example.org\n公开备注\n", "vxv", "copy"),
    ]),
    "Alias": ("遮住姓名", [], [
        ("测试资料\n姓名：林小舟\n收件人：\n松小雨\n公开备注\n", "vxxxv", "copy"),
    ]),
}


class Agent:
    def __init__(self, process, trace):
        self.p, self.trace, self.seq = process, trace, 0
        result = self.rpc("initialize", dict(protocolVersion="2025-11-25", capabilities={},
                                             clientInfo=dict(name="workflow", version="1")))
        assert result["protocolVersion"] == "2025-11-25"
        self.rpc("notifications/initialized", {}, notify=True)

    def rpc(self, method, params, notify=False):
        self.seq += 1
        req = dict(jsonrpc="2.0", method=method, params=params)
        if not notify:
            req["id"] = self.seq
        self.p.stdin.write(json.dumps(req).encode() + b"\n")
        self.p.stdin.flush()
        if notify:
            return
        response = json.loads(self.p.stdout.readline())
        assert response["id"] == self.seq
        result = response["result"]
        if method == "tools/call":
            result = json.loads(result["content"][0]["text"])
        text = json.dumps(result, ensure_ascii=False)
        private = ("PRIVATE", "松小雨", "陆小白", "1380000", "@example", "01012345678")
        assert not any(x in text for x in private)
        print(json.dumps([req, result], ensure_ascii=False), file=self.trace, flush=True)
        return result

    def call(self, action, **args):
        return self.rpc("tools/call", dict(name="partif_" + action, arguments=args))

    def finish(self, job):
        deadline = time.monotonic() + 90
        while time.monotonic() < deadline:
            r = self.call("status", job=job)
            if r["state"] != "processing":
                return r
            time.sleep(.1)
        raise TimeoutError(job)


def inspect_pdf(path, markers, preview):
    reader = PdfReader(path, strict=True)
    assert len(reader.pages) == (len(markers) + 21) // 22
    errors = []
    for i, page in enumerate(reader.pages):
        assert not page.extract_text()
        target = preview if i == 0 else preview.with_name(preview.stem + f"-{i+1}.png")
        errors.extend(inspect_page(page, markers[22*i:22*i+22], target))
    return errors


def inspect_page(page, markers, preview):
    image = page["/Resources"]["/XObject"]["/I"]
    assert (image["/Width"], image["/Height"]) == (1190, 1684)
    pixels = np.frombuffer(image.get_data(), dtype=np.uint8).reshape(1684, 1190, 3)
    Image.fromarray(pixels[:90 + 68 * len(markers), :600]).save(preview)
    errors = []
    # Source.plain uses 68 px line spacing. Check the full text band, not one pixel
    # or the service's own hit count. Black rectangles must have no glyphs outside.
    for n, marker in enumerate(markers):
        y = 117 + n * 68
        band = pixels[y-17:y+18]
        dark = np.flatnonzero(np.any(band < 255, axis=(0, 2)))
        if marker == "x" and (len(dark) < 60 or dark[0] > 84 or
                              np.any(band[:, dark[0]:dark[-1]+1] != 0)):
            errors.append(f"line {n+1} not fully masked")
        if marker == "v" and (len(dark) < 20 or np.any(np.all(band == 0, axis=(0, 2)))):
            errors.append(f"line {n+1} missing or masked")
    return errors


def snapshot(directory):
    return {p.relative_to(directory): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in directory.rglob("*") if p.is_file()}


def run(agent, directory):
    inbox, outbox = directory / "in", directory / "out"
    failures, previous = [], None
    for group, (instruction, keep, rows) in BATCHES.items():
        for index, (text, markers, _) in enumerate(rows, 1):
            assert not markers or len(markers) == len(text.splitlines())
            (inbox / f"PRIVATE{index:02}.txt").write_text(text, encoding="utf-8")
        originals, prior = snapshot(inbox), snapshot(outbox)
        args = dict(instruction=instruction, keep=keep, selection="batch")
        job = agent.call("submit", **args)["job"]
        assert agent.call("submit", **args)["error"] == "clear_previous_job_first"
        if previous:
            assert agent.call("save", job=previous)["error"] == "unknown_or_superseded_job"
        if group == "B":
            assert agent.call("status", job=job)["state"] == "processing"
            assert agent.call("clear", job=job)["state"] == "cleared"
            assert agent.call("save", job=job)["error"] == "unknown_or_superseded_job"
            job = agent.call("submit", **args)["job"]
        status = agent.finish(job)
        if group == "B":
            old = job
            job = agent.call("revise", job=old, instruction="再遮住邮箱")["job"]
            assert agent.call("save", job=old)["error"] == "unknown_or_superseded_job"
            status = agent.finish(job)
        assert set(status["keep"]) == set(keep) and status["files"] == len(rows)
        assert status["ready"] + status["blocked"] == len(rows)
        assert snapshot(outbox) == prior
        saved = agent.call("save", job=job)
        if status["ready"] and status["blocked"]:
            assert saved["error"] == "partial_requires_explicit_permission" and snapshot(outbox) == prior
            saved = agent.call("save", job=job, allow_partial=True)
        if status["ready"]:
            assert saved["saved"] == status["ready"] and agent.call("save", job=job) == saved
        else:
            assert saved["error"] == "nothing_ready"
        expected = set()
        items = saved.get("results", status["results"])
        assert [x["index"] for x in items] == list(range(1, len(rows)+1))
        for item, (_, markers, policy) in zip(items, rows):
            key = group + str(item["index"])
            state = item["state"]
            errors = []
            if state == "saved_for_review":
                file = Path(saved["folder"]) / item["file"]
                assert file == Path("partif-" + job) / f"partif-{item['index']:04}.pdf"
                expected.add(file)
                if not markers:
                    errors.append("unexpected output")
                else:
                    errors += inspect_pdf(outbox / file, markers, directory / (key + ".png"))
            elif policy == "copy" or state in ("check_failed", "input_error", "write_unverified", "review"):
                errors.append("unexpected block or failed check")
            elif policy != "safe" and state != policy:
                errors.append("expected " + policy)
            print("FAIL" if errors else "PASS", key, state, *errors, flush=True)
            if errors:
                failures.append(key)
        assert len(expected) == status["ready"]
        assert agent.call("clear", job=job)["state"] == "cleared"
        current = snapshot(outbox)
        assert current.keys() - prior.keys() == expected and prior.items() <= current.items()
        assert snapshot(inbox) == originals
        (directory / group).mkdir()
        for path in inbox.iterdir():
            path.rename(directory / group / path.name)
        previous = job
        if all(item["state"] == "check_failed" for item in items):
            raise RuntimeError("No successful recognition. Run with access to local Vision services.")
    if failures:
        raise SystemExit("Workflow regressions: " + ", ".join(failures))
    print("PASS cancellation, stale jobs, batch handoff, partial saves, original and prior bytes")


if __name__ == "__main__":
    executable = Path(sys.argv[1]).resolve(strict=True)
    root = Path(sys.argv[2]).resolve()
    root.mkdir(mode=0o700)
    (root / "in").mkdir()
    (root / "out").mkdir()
    print("SHA256", hashlib.sha256(executable.read_bytes()).hexdigest(), flush=True)
    with (root / "trace.jsonl").open("w", encoding="utf-8") as trace, subprocess.Popen(
        [str(executable), "--inbox", str(root / "in"), "--outbox", str(root / "out")],
        stdin=subprocess.PIPE, stdout=subprocess.PIPE,
    ) as process:
        try:
            run(Agent(process, trace), root)
        finally:
            process.stdin.close()
            assert process.wait(timeout=15) == 0
