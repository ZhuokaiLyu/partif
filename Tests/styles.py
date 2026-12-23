"""Validate policy over real MCP stdio with the synthetic booking fixture."""
import json, shutil, subprocess, sys, tempfile, time
from pathlib import Path
tool = Path(sys.argv[1]).resolve(strict=True)
root = Path(sys.argv[2]).resolve()
root.mkdir(mode=0o700)
with tempfile.TemporaryDirectory() as temp:
    config = Path(temp)/"config.json"
    inbox = Path(temp)/"in"
    inbox.mkdir()
    source = inbox/"private.png"
    shutil.copyfile(Path(__file__).with_name("booking.png"), source)
    original = source.read_bytes()
    args = [str(tool), "--inbox", str(inbox), "--outbox", str(root), "--style", str(config)]
    for bad in [{}, {"mode":"auto","favorite":"素笺","allowed":["未授权"]},
                {"mode":"fixed","favorite":"纯黑","allowed":[],"folder":"/"},
                {"mode":"auto","favorite":"素笺","allowed":["纯黑","纯黑"]}]:
        config.write_text(json.dumps(bad))
        x = subprocess.run(args, input=b'', capture_output=True, timeout=5)
        assert x.returncode==1 and b'Invalid local style profile' in x.stderr
    print('PASS invalid configuration rejected')
    for mode, applied, suggestion in [('fixed','素笺',''),('suggest','素笺','海蓝雾墨'),('auto','海蓝雾墨','')]:
        policy = dict(mode=mode, favorite='素笺', allowed=['海蓝雾墨','纯黑','松绿胶带'])
        config.write_text(json.dumps(policy,ensure_ascii=False))
        before = config.read_bytes()
        p = subprocess.Popen(args, stdin=subprocess.PIPE,stdout=subprocess.PIPE)
        def call(method, params, notify=False):
            req=dict(jsonrpc="2.0",method=method,params=params)
            if not notify: req['id']=1
            p.stdin.write(json.dumps(req).encode()+b'\n')
            p.stdin.flush()
            if notify:return
            reply=p.stdout.readline().decode()
            assert not any(x in reply for x in ['林小舟','138 0000 0000','private.png',temp])
            return json.loads(reply)['result']
        def run(name, error=None, **kw):
            x=call('tools/call',dict(name="partif_"+name,arguments=kw))
            r=json.loads(x['content'][0]['text'])
            assert x['isError']==bool(error) and r.get('error')==error, r
            return r
        def wait(r):
            for _ in range(600):
                if r['state']!='processing':break
                time.sleep(.06)
                r=run('status',job=r['job'])
            assert r['state']=='ready',r
            return r
        try:
            call('initialize',dict(protocolVersion="2025-11-25"))
            call('notifications/initialized',{},True)
            catalog = call('tools/list',{})['tools']
            assert len(catalog)==5
            for item in catalog:
                if item['name'] in ['partif_submit','partif_revise']:
                    desc=item['description']
                    assert 'policy: '+mode in desc and 'Favorite: 素笺' in desc
                    assert ('松绿胶带' in desc)==(mode=='auto')
            run('submit','bad_scene',instruction='遮住姓名',scene='unknown')
            run('submit','style_not_permitted',instruction='用朱红飞白遮住姓名')
            if mode!='auto':
                run('submit','style_not_permitted',instruction='用海蓝雾墨遮住姓名')
            inventory=set(root.iterdir())
            r=wait(run('submit',instruction='遮住姓名和电话',keep=['入住','房型']))
            assert set(root.iterdir())==inventory
            assert r['style']==dict(mode=mode,applied=applied,suggestion=suggestion,scene="travel",
                                     source='scene' if mode=='auto' else 'favorite'),r
            assert r['regions']==2 and r['requires_review']
            run('revise','style_not_permitted',job=r['job'],instruction='换成朱红飞白')
            a=run('save',job=r['job'])
            assert a['saved']==1
            output=root/a['folder']/a['results'][0]['file']
            shutil.copyfile(output, root/(mode+'.png'))
            run('clear',job=r['job'])
            if mode=='auto':
                override = wait(run('submit', instruction='用松绿胶带遮住姓名和电话',scene='travel'))
                assert override['style']['applied']=='松绿胶带' and override['style']['source']=='explicit'
                run('clear',job=override['job'])
                for scene,want in [('document','纯黑'),('chat','素笺'),('photo','素笺'),('support','纯黑'),(None,'素笺')]:
                    t=wait(run('submit',instruction='遮住姓名和电话',**({'scene':scene} if scene else {})))
                    assert t['style']['applied']==want,t
                    run('clear',job=t['job'])
            assert config.read_bytes()==before and source.read_bytes()==original
            print('PASS',mode,r['style'],flush=True)
        finally:
            p.stdin.close()
            assert p.wait(timeout=10)==0
    assert (root/'fixed.png').read_bytes()==(root/'suggest.png').read_bytes()!=(root/'auto.png').read_bytes()
    print("PASS unchanged originals and profiles, identical fixed/suggest renders, allow-list enforcement")
