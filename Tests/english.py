from pathlib import Path
import tempfile,json,subprocess,sys
cli=Path(sys.argv[1]).resolve()
with tempfile.TemporaryDirectory() as tmp:
 f=Path(tmp)/'input.txt'
 def run(text,instr,status,**kw):
  f.write_text(text)
  p=subprocess.run([cli], input=json.dumps(dict(inputs=[str(f)],instruction=instr,**kw)).encode(),capture_output=True)
  r=json.loads(p.stdout)
  print(p.returncode, instr, r.get('error',r.get('results')),flush=True)
  assert p.returncode==status and f.read_text()==text
  return r
 cases=json.loads(Path(__file__).with_name('i18n-fixtures.json').read_text())
 for i in cases['negative_instructions']+['Hide emails,','Use to hide names.','Hide phone numbers and unknown data.']:
  assert run("Name: Morgan Vale",i,1)['error']=='bad_instruction'
 for row in cases['fictional_records'][:3]:
  content='\n'.join(k.replace('_',' ').title()+': '+v for k,v in row.items() if k not in ('kind','safe_instruction'))
  run(content,row['safe_instruction'],0)
 run('Email: test@example.org\nError Code: E407\nError Code: E502','Hide email addresses, keep error codes.',2)
 run('Email: test@example.org\nError Code:', 'Hide emails, keep error codes.',2)
 run('Email: test@example.org\n/opt/demo/test.log\nError Code: E407',cases['positive_instructions'][0],0)
 run('Phone: +1 202-555-0142','Redact phone numbers.',0)
 print('PASS English fixtures, missing and ambiguous fields, rejection and untouched inputs')
