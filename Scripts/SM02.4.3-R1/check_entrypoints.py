#!/usr/bin/env python3
"""Boundedly execute startup of all qualification entry points using admission."""
import os,pathlib,re,subprocess,tempfile
repo=pathlib.Path(__file__).resolve().parents[2]
helper='Scripts/SM02.4.3-R1/client-admission.inc'
expected={'Scripts/SM02.4.3/preflight.sh','Scripts/SM02.4.3/qualify.sh'}
found=set()
for p in (repo/'Scripts').rglob('*.sh'):
 text=p.read_text(); rel=p.relative_to(repo).as_posix()
 if re.search(r'\b(?:source|\.)\s+Scripts/SM02\.4\.3(?:-R1)?/(?:mac-qualification|mac-render-qualification)\.inc\b',text) or re.search(r'(?m)^\s*(?:if\s+)?client_prepare\b',text):found.add(rel)
assert found==expected,('entry-point membership changed',sorted(found),sorted(expected))
with tempfile.TemporaryDirectory(prefix='sm0243-entrypoint-') as tmp:
 for rel in sorted(found):
  source=(repo/rel).read_text(); marker='\n{\n'; assert source.count(marker)==1,(rel,'unexpected prologue')
  prologue=source.split(marker,1)[0]+'\n'
  assert re.search(r'(?m)^source '+re.escape(helper)+r'\s*$',prologue),(rel,'unconditional helper import missing')
  check=prologue+'\nfor name in stage client_prepare client_guard client_stage; do declare -F "$name" >/dev/null || exit 1; done\nprintf "functions-loaded\\n"\n'
  env=dict(os.environ,GITHUB_WORKSPACE=str(repo),RUNNER_TEMP=tmp)
  p=subprocess.run(['bash','-c',check],cwd=repo,env=env,text=True,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=10)
  assert p.returncode==0 and p.stdout.strip()=='functions-loaded',(rel,p.returncode,p.stdout,p.stderr)
  print(rel+': functions loaded')
