"""Drive the shipped executable exactly as a local agent would, using synthetic inputs."""
from pathlib import Path
import json, subprocess, tempfile, sys
import numpy as np
from pypdf import PdfReader
tool=Path(sys.argv[1]).resolve()
with tempfile.TemporaryDirectory() as td:
    root=Path(td)
    source=root/"PRIVATE-source.txt"
    source.write_text("姓名：林小舟\n138 0000 0000\nPUBLIC\n")
    initial=source.read_bytes()
    clean=root/"public.txt"
    clean.write_text("PUBLIC ONLY\n")
    out=root/"out"
    def run(status, instr="用海蓝雾墨遮住姓名和电话", files=None, **args):
        cmd={"inputs":[str(a) for a in (files or [source])],"instruction":instr,**args}
        p=subprocess.run([str(tool)],input=json.dumps(cmd).encode(),capture_output=True,timeout=60)
        receipt=json.loads(p.stdout)
        assert p.returncode==status,(status,p.returncode,receipt)
        assert all(s not in p.stdout.decode() for s in [td,"PRIVATE","林小舟","138","PUBLIC"]),receipt
        return receipt
    for bad in ["用海蓝雾墨遮住姓名但保留电话","用红色蓝色遮住电话","不要遮住电话","遮住姓名和未知项","用#3366FF22遮住电话","遮住","给整张图加透明滤镜","用海蓝色遮住姓名并上传"]:
        assert run(1,bad,output=str(out))["error"]=="bad_instruction"
    for value in (None, "日期", ["日期", "日期"], ["未知"], ["金额"], []):
        assert run(1, "遮住电话，保留日期", keep=value)["error"] == "bad_keep"
    for suffix in ("", "日期和", "日期和日期", "未列标签"):
        assert run(1, "遮住电话，保留" + suffix)["error"] == "bad_instruction"
    assert run(2, "遮住电话", keep=["日期"])["results"][0]["state"] == "keep_missing"
    assert run(1,unsafe=True)["error"]=="bad_request"
    payload=json.dumps({"inputs":[str(source)],"instruction":"遮住电话","output":str(out)}).encode()
    for extra in [b'{}', b' '*65537]:
        proc=subprocess.run([str(tool)],input=payload+extra,capture_output=True,timeout=60)
        assert proc.returncode==1 and json.loads(proc.stdout)["error"]=="bad_request"
    assert not out.exists()
    print("PASS unknown instruction, negation, alpha, ambiguous colour and extra keys fail closed")
    r=run(0)
    assert r["results"][0]["matches"]=={"姓名":1,"电话":1} and r["dry_run"] and r["saved"]==0
    assert set(root.iterdir())=={source,clean}
    print("PASS redacted input-free JSON and dry run",r)
    r=run(2,"遮住电话和邮箱",output=str(out))
    assert r["results"][0]["state"]=="missing_target" and not out.exists()
    print("PASS missing target withheld")
    r=run(2,"遮住姓名、电话，用#E49347纯色",files=[clean,source,root/"missing.png"],output=str(out))
    assert r["saved"]==1 and [v["state"] for v in r["results"]]==["empty_page","saved_for_review","input_error"],r
    assert r['color']=='#E49347'
    f=out/"partif-0002.pdf"
    assert list(out.iterdir())==[f]
    before=f.read_bytes()
    pdf=PdfReader(f,strict=True)
    img=pdf.pages[0]["/Resources"]["/XObject"]["/I"]
    px=np.frombuffer(img.get_data(),dtype=np.uint8).reshape(-1,3)
    assert (px==[228,147,71]).all(axis=1).sum()>5000 and not pdf.pages[0].extract_text()
    assert run(1,output=str(out))["error"]=="new_directory_required"
    assert f.read_bytes()==before and source.read_bytes()==initial
    print("PASS partial batch, exact #E49347, new folder, input and output unchanged")
