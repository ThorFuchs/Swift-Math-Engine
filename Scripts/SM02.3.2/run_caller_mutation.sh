#!/usr/bin/env bash
# Expected-failure control against the original K201 caller and disposable bytes.
set -uo pipefail
out="${1:?evidence output}"
scratch="${2:?owned mutation root}"
platform="${3:?linux or macos}"
phase="${5:-between}"
if [ "$phase" = between ]; then details="$out/caller-mutation-details"; elif [ "$phase" = during ]; then details="$out/caller-mutation-during-details"; else exit 1; fi
mkdir -p "$details"
file="$scratch/Evidence/Admission/E18/K201/sources.jsonl"
target="$PWD/Evidence/Admission/E18/K201/sources.jsonl"
expected=86a0753c9efc4dd328869fcdea63b61419760ed2c806ba7ac81eb147adbcc9f6
python3 - "$file" "$expected" <<'PY'
import hashlib,pathlib,sys
p=pathlib.Path(sys.argv[1]);h=hashlib.sha256()
with p.open('rb') as f:
 while True:
  b=f.read(65536)
  if not b:break
  h.update(b)
assert p.stat().st_size==132095485 and h.hexdigest()==sys.argv[2]
with p.open('rb') as f:f.seek(-1,2);assert f.read()==b'\n'
PY
if [ "$?" -ne 0 ]; then echo 'original scratch bytes not verified'; exit 1; fi
clang --version > "$details/clang-version.log" 2>&1
if [ "$platform" = macos ]; then
 lib="$details/interposer.dylib"
 clang -dynamiclib Scripts/SM02.3.2/mutate_between_passes.c -o "$lib" > "$details/interposer-build.log" 2>&1 || exit 1
 swiftbin="$(xcrun --find swift)"
 frameworks="$(xcode-select -p)/Platforms/MacOSX.platform/Developer/Library/Frameworks"
 libraries="$(xcode-select -p)/Platforms/MacOSX.platform/Developer/usr/lib"
else
 lib="$details/interposer.so"
 clang -shared -fPIC Scripts/SM02.3.2/mutate_between_passes.c -ldl -o "$lib" > "$details/interposer-build.log" 2>&1 || exit 1
fi
if [ "${4:-}" ]; then binpath="$(swift build --scratch-path "$4" --show-bin-path)"; else binpath="$(swift build --show-bin-path)"; fi
if [ "$platform" = macos ]; then
 helper="$(dirname "$swiftbin")/../libexec/swift/pm/swiftpm-testing-helper"
 binary="$binpath/RhoeMathMathMLTests.xctest/Contents/MacOS/RhoeMathMathMLTests"
 test -f "$helper" && test -f "$binary" || { echo 'original Swift Testing helper or bundle unavailable'; exit 1; }
else
 # Non-Darwin Swift Testing uses executable test products directly. Resolve
 # the actual product containing the original K201 test, and retain inventory.
 binary="$(python3 - "$binpath" "$details/binary-inventory.txt" <<'PY'
import hashlib,mmap,os,pathlib,sys
roots={pathlib.Path(sys.argv[1]).resolve(),pathlib.Path('.build').resolve()};scanned=set();matches=[];inventory=[]
for root in sorted(roots):
 if not root.is_dir():continue
 for p in root.rglob('*'):
  if not p.is_file() or not os.access(p,os.X_OK):continue
  if '.xctest' not in str(p) and 'RhoeMathMathMLTests' not in str(p):continue
  display=str(p)
  p=p.resolve()
  if p in scanned:continue
  scanned.add(p)
  with p.open('rb') as f:
   if f.read(4)!=b'\x7fELF':continue
   with mmap.mmap(f.fileno(),0,access=mmap.ACCESS_READ) as data:
    found=data.find(b'k19FullHistorical1221SourceAnd1101CoreReplayKeeps967BundlesAndEnumeratesNumericChanges')>=0
   inventory.append((display,found))
   if found and p.name=='RhoeMathMathMLTests.so':
    runner=p.with_name('RhoeMathMathMLTests-test-runner')
    assert runner.is_file() and os.access(runner,os.X_OK),runner
    matches.append((runner,p))
   elif found and '.so' not in p.name:matches.append((p,None))
pathlib.Path(sys.argv[2]).write_text(''.join(str(found)+' '+name+'\n' for name,found in sorted(inventory)))
assert matches, 'no executable K201 test product; see binary inventory'
by_hash={}
for p,module in matches:
 h=hashlib.sha256()
 with (module or p).open('rb') as f:
  while b:=f.read(65536):h.update(b)
 by_hash.setdefault(h.hexdigest(),[]).append((p,module))
assert len(by_hash)==1, 'multiple distinct K201 test products: '+str(matches)
runner,module=sorted(next(iter(by_hash.values())),key=lambda x:str(x[0]))[0]
if module:pathlib.Path(sys.argv[2]).with_name('test-module.sha256').write_text(next(iter(by_hash))+'\n')
print(runner)
PY
)" || exit 1
fi
python3 - "$binary" "$details/test-binary.sha256" <<'PY'
import hashlib,pathlib,sys
p=pathlib.Path(sys.argv[1]);h=hashlib.sha256()
with p.open('rb') as f:
 while b:=f.read(65536):h.update(b)
pathlib.Path(sys.argv[2]).write_text(h.hexdigest()+'\n')
PY
export SM0232_MUTATION_TARGET="$target" SM0232_MUTATION_OFFSET=132095484 SM0232_MUTATION_MARKER="$details/marker" SM0232_MUTATION_PHASE="$phase"
if [ "$platform" = macos ]; then
 export DYLD_INSERT_LIBRARIES="$lib" DYLD_FRAMEWORK_PATH="$frameworks" DYLD_LIBRARY_PATH="$libraries"
else
 export LD_PRELOAD="$lib"
 export LD_LIBRARY_PATH="$(dirname "$binary")${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi
if [ "$platform" = macos ]; then
 "$helper" --test-bundle-path "$binary" --jobs 2 --filter k19FullHistorical1221 "$binary" --testing-library swift-testing > "$details/actual-caller.log" 2>&1
else
 "$binary" --jobs 2 --filter k19FullHistorical1221 --testing-library swift-testing > "$details/actual-caller.log" 2>&1
fi
result=$?
unset DYLD_INSERT_LIBRARIES DYLD_FRAMEWORK_PATH DYLD_LIBRARY_PATH LD_PRELOAD
printf '%s\n' "$result" > "$details/actual-caller.exit"
python3 - "$details" "$file" "$expected" "$phase" <<'PY'
import hashlib,json,pathlib,sys
root=pathlib.Path(sys.argv[1]);file=pathlib.Path(sys.argv[2]);expected=sys.argv[3];phase=sys.argv[4]
status=int((root/'actual-caller.exit').read_text());log=(root/'actual-caller.log').read_text(errors='replace')
marker='changed-before-second-open' if phase=='between' else 'changed-after-65536-second-pass-bytes'
assert status!=0 and (root/'marker').read_text()==marker+'\n'
assert 'k19FullHistorical1221SourceAnd1101CoreReplayKeeps967BundlesAndEnumeratesNumericChanges' in log
assert 'Evidence stream hash/length mismatch' in log and 'B18_K19_ACTUAL_FRAMEWORK_REPLAY_LEDGER=' not in log
h=hashlib.sha256()
with file.open('rb') as f:
 while True:
  b=f.read(65536)
  if not b:break
  h.update(b)
assert file.stat().st_size==132095485 and h.hexdigest()!=expected
record={'case':'original K201 caller; disposable input modified '+phase+' passes' if phase=='between' else 'original K201 caller; disposable input modified during second-pass consumption','inputBytes':132095485,'originalSHA256':expected,'changedSHA256':h.hexdigest(),'marker':marker,'callerExit':status,'readerRefusal':'Evidence stream hash/length mismatch','publishedReplayLedger':False}
(root/'result.json').write_text(json.dumps(record,indent=2,sort_keys=True)+'\n');print(json.dumps(record,sort_keys=True))
PY
