"""Exercise partif-agent over its real stdio MCP transport. Only use synthetic inputs."""
import sys, time, subprocess, tempfile, json, shutil
from pathlib import Path
tool=Path(sys.argv[1]).resolve(strict=True)
sample=Path(sys.argv[2]).resolve(strict=True)
out=Path(sys.argv[3]).resolve()
out.mkdir(mode=0o700)
with tempfile.TemporaryDirectory() as tmp:
    inbox=Path(tmp)/'private'
    inbox.mkdir()
    original=inbox/'PRIVATE-input.png'
    shutil.copyfile(sample,original)
    p=subprocess.Popen([str(tool),'--inbox',str(inbox),'--outbox',str(out)],stdin=subprocess.PIPE,stdout=subprocess.PIPE)
    seq=0
    def rpc(method,params,notify=False):
        global seq
        seq+=1
        req=dict(jsonrpc='2.0',method=method,params=params)
        if not notify:req.update(id=seq)
        p.stdin.write(json.dumps(req,ensure_ascii=False).encode()+b'\n')
        p.stdin.flush()
        if notify:return
        line=p.stdout.readline().decode()
        assert not any(s in line for s in ['林小舟','138 0000 0000',tmp,'PRIVATE-input',str(out)])
        data=json.loads(line)
        readable=json.dumps(data,ensure_ascii=False)
        assert not any(s in readable for s in
            ['顾云生','敏感测试','private-sender','@example.test','PRIVATE-input',tmp,str(out)])
        assert data['id']==seq and 'result' in data,data
        return data['result']
    def use(name,fail=False,**args):
        r=rpc('tools/call',{'name':'partif_'+name,'arguments':args})
        j=json.loads(r['content'][0]['text'])
        assert r['isError']==fail,(name,j)
        return j
    def finish(job):
        end=time.monotonic()+45
        while time.monotonic()<end:
            result=use('status',job=job)
            if result['state']!='processing':return result
            time.sleep(0.07)
        raise TimeoutError(job)
    try:
        assert rpc('initialize',{'protocolVersion':'2025-11-25','capabilities':{},'clientInfo':{'name':'local-test','version':'1'}})['protocolVersion']=='2025-11-25'
        rpc('notifications/initialized',{},True)
        assert len(rpc('tools/list',{})['tools'])==5
        print('PASS initialize, tools/list, 5 tools',flush=True)
        assert use('submit',True,instruction='遮住电话',path='/tmp')['error']
        assert use('submit',True,instruction='遮住电话',keep=['unknown'])['error']
        assert use('submit',True,instruction='只遮住电话前两位')['error']
        print('PASS unknown key, unsupported preservation label, unimplemented condition',flush=True)
        jobs=[]
        current=None
        def turn(command,expect,save=False,**extra):
            global current
            start=time.monotonic()
            start_result=use('revise',instruction=command,job=current,**extra) if current else use('submit',instruction=command,**extra)
            latency=round(1000*(time.monotonic()-start),2)
            previous=current
            current=start_result['job']
            assert start_result['state']=='processing'
            assert rpc('ping',{})=={}
            if previous:
                assert use('save',True,job=previous)['error']=='unknown_or_superseded_job'
            result=finish(current)
            elapsed=round((time.monotonic()-start)*1000,1)
            print(command,latency,elapsed,result,flush=True)
            assert result['state']==expect,(expect,result)
            if save:
                result=use('save',job=current)
                assert result['saved']==1 and use('save',job=current)==result
            elif expect=='blocked':assert use('save',True,job=current)['error']=='nothing_ready'
            jobs.append(dict(command=command,submit_ms=latency,until_observed_ms=elapsed,report=result))
            return result
        english=turn('Use ocean blue frosted ink to hide names and phone numbers.', 'ready',keep=['check-in','room type'])
        assert english['keep_en']==['check-in','room type'] and english['keep']==['入住','房型']
        assert turn('Change to pine green tape.', 'ready')['style']['applied']=='松绿胶带'
        assert turn('Also hide emails.', 'blocked')['results'][0]['state']=='missing_target'
        use('clear',job=current)
        current=None
        r=turn('用海蓝雾墨遮住姓名和电话','ready',keep=['入住','房型'])
        assert r["results"][0]["checks"] == {"verified_pages":1, "preserved_rows":2}, r
        assert not list(out.iterdir())
        original.write_bytes(b'CHANGED AFTER CAPTURE')
        first=use('save',job=current)
        assert first['saved']==1 and use('save',job=current)==first
        jobs[-1]['saved_report']=first
        assert use('revise',True,job=current,instruction='遮住电话')['error']=='unsupported_revision'
        second=turn('换成松绿胶带','ready',True)
        assert second['keep']==['入住','房型']
        for cmd in ['再遮住邮箱','换成朱红']:
            r=turn(cmd,'blocked')
            assert '邮箱' in r['instruction'] and r['results'][0]['state']=='missing_target'
        assert len(list(out.iterdir()))==2
        print('PASS async acknowledgement, ping, guarded rows, byte snapshot, revisions, stale save refused, no duplicate, blocked edits',flush=True)
        use('clear',job=current)
        from PIL import Image, ImageDraw, ImageFont
        chat = Image.new('RGB',(828,3700),'white')
        painter = ImageDraw.Draw(chat)
        font = ImageFont.truetype('/System/Library/Fonts/Hiragino Sans GB.ttc',29)
        painter.text((36,30),'邮箱 private-sender@example.test',font=font,fill='black')
        for y in [164,625,1400,2120,3518]:
            painter.text((68,y),'回复 顾云生：  敏感测试',font=font,fill='#505050')
        chat.save(original)
        current=None
        turn('遮住邮箱','ready')
        held=turn('再遮住引用昵称','blocked')
        assert held['results'][0]['state']=='repeated_name',held
        assert len(list(out.iterdir()))==2
        use('clear',job=current)
        print('PASS mixed quote revision: withheld, no sender or text in decoded MCP responses',flush=True)
        shutil.copyfile(sample,original)
        for label,why in [('电话','keep_conflict'),('错误码','keep_missing')]:
            j=use('submit',instruction='遮住电话',keep=[label])['job']
            r=finish(j)
            assert r['results'][0]['state']==why,r
            use('clear',job=j)
        print('PASS required row conflict and missing preservation label',flush=True)
        bad=inbox/'empty.txt'
        bad.write_text('PUBLIC CONTENT')
        assert use('submit',True,instruction='遮住电话')['error']=='multiple_inputs_specify_batch'
        current=None
        partial=turn('遮住电话','partial',selection='batch')
        assert partial['blocked']==1 and partial['ready']==1
        assert use('save',True,job=current)['error']=='partial_requires_explicit_permission'
        assert use('save',True,job=current,allow_partial=1)['error']=='boolean_required'
        saved=use('save',job=current,allow_partial=True)
        assert saved['saved']==1 and len(list(out.iterdir()))==3
        jobs[-1]['saved_report']=saved
        use('clear',job=current)
        job=use('submit',instruction='遮住电话',selection='batch')['job']
        use('clear',job=job)
        assert use('status',True,job=job)['error']=='unknown_or_superseded_job'
        bad.unlink()
        bad.symlink_to(original)
        assert use('submit',True,instruction='遮住电话',selection='batch')['error']=='input_unavailable'
        print('PASS partial batch, explicit subset save, clear, reject symlink and cross-job access',flush=True)
    finally:
        p.stdin.close()
        assert p.wait(timeout=10)==0
    (out/'trace.json').write_text(json.dumps(jobs,ensure_ascii=False,indent=2)+'\n')
