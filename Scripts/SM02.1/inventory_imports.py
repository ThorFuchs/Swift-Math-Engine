#!/usr/bin/env python3
"""Verify imported paths against the approved manifest and a supplied donor Git object store."""
import argparse, csv, hashlib, io, os, re, stat, subprocess
from pathlib import Path

p=argparse.ArgumentParser(); p.add_argument('--donor-git',required=True); p.add_argument('--output',required=True); args=p.parse_args()
root=Path(__file__).resolve().parents[2]; donor=args.donor_git; commit='591a1745c4243d28b460c33d2fa47d94f05fbd51'; tree='b3dfe605a0668d522fbda513040958b39028c9ce'
git=['git','--git-dir='+donor]
assert subprocess.check_output(git+['rev-parse',commit+'^{tree}'],text=True).strip()==tree
rows=list(csv.DictReader((root/'Docs/SM00/MigrationFiles.tsv').open(),delimiter='\t'))
selected={'RhoeMath','RhoeMathModel','RhoeMathNotation','RhoeMathCatalog','RhoeMathNotationTests'}
extra={'Tests/RhoeMathContractTests/'+x+'.swift' for x in ['AdmittedNativeBindingTests','ConvergenceSelectionTests','FeatureDotlessContractTests','FontStyleContractTests','OpenTypeTextFaceContractTests','OperatorDelimiterContractTests','RawDataContractTests','SymbolAtomContractTests','TableContractTests','TextAccentCommandTests','TextMacroWorkBudgetTests','TextStyleIntentTests','W23RegistryTests','W24SharedContractTests']}
extra|={'Tests/RhoeMathOpenTypeSharedTests/'+x+'.swift' for x in ['DisplayEnvironmentContractTests','W26StructuralContextTests']}
rows=[r for r in rows if r['donor_target'] in selected or r['path'] in extra]
assert len(rows)==141 and len(extra)==16
blob=lambda b: hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()
pat=re.compile(r'SHA256\.hash\(data:\s*data\)\.map\s*(?:\(\{\s*String\(format:\s*"%02x",\s*\$0\)\s*\}\)|\{\s*String\(format:\s*"%02x",\s*\$0\)\s*\})\.joined\(\)')
output=[]; changes=[]
for r in sorted(rows,key=lambda x:x['path']):
 path=r['path']; spec=subprocess.check_output(git+['ls-tree',commit,'--',path],text=True).strip(); meta,name=spec.split('\t'); mode,kind,oid=meta.split()
 assert name==path and (mode,kind,oid)==(r['mode'],'blob',r['git_object'])
 source=subprocess.check_output(git+['cat-file','blob',oid]); assert len(source)==int(r['bytes']) and hashlib.sha256(source).hexdigest()==r['sha256_where_hashed'] and blob(source)==oid
 dst=root/path; assert dst.is_file() and not dst.is_symlink() and stat.S_IMODE(dst.stat().st_mode)==0o644
 actual=dst.read_bytes(); expected=source; count=0; rule='byte-identical'
 if path.startswith('Sources/RhoeMathCatalog/') and path.endswith('.swift') and b'import CryptoKit' in source:
  text=source.decode(); text=text.replace('import CryptoKit','import SwiftMathDigest'); text,count=pat.subn('Digest.hex(Digest.sha256(data))',text)
  if count==0: text=text.replace('import SwiftMathDigest\n','')
  assert 'SHA256.hash' not in text
  expected=text.encode(); rule='digest-boundary' if count else 'remove-unused-CryptoKit-import'
 assert actual==expected,path
 output.append([path,mode,oid,len(source),hashlib.sha256(source).hexdigest(),path,blob(actual),len(actual),hashlib.sha256(actual).hexdigest(),rule])
 if rule!='byte-identical': changes.append((path,count,oid,blob(actual)))
out=Path(args.output); out.parent.mkdir(parents=True,exist_ok=True)
with out.open('w',newline='') as f:
 w=csv.writer(f,delimiter='\t',lineterminator='\n'); w.writerow(['donor_path','mode','donor_blob','donor_bytes','donor_sha256','destination','destination_blob','destination_bytes','destination_sha256','transformation']); w.writerows(output)
print('verified',len(output),'files;',len(changes),'transformed catalog files;',sum(x[1] for x in changes),'hash call sites')
for c in changes: print(*c,sep='\t')
