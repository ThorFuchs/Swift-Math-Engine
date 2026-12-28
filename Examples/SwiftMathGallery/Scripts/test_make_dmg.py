#!/usr/bin/env python3
"""Checks when make-dmg.sh and the Gallery DMG workflow refuse an image.

Usage: python3 Examples/SwiftMathGallery/Scripts/test_make_dmg.py

Runs make-dmg.sh with stand-ins for Apple's tools, so that a missing
certificate, a missing notary key, a rejected submission and a failed
Gatekeeper check can be tried on any system, without credentials. The real
signing and notarization happen only in the workflow.
"""
import os
import pathlib
import re
import subprocess
import tempfile
import unittest

SCRIPT = pathlib.Path(__file__).resolve().parent / 'make-dmg.sh'
REPO = SCRIPT.parents[3]
WORKFLOW = REPO / '.github' / 'workflows' / 'gallery-dmg.yml'

# Each stand-in writes its call to $CALLS. NOTARY_STATUS and FAIL choose what
# the notary service answers and which check fails.
TOOLS = {
    'xcodebuild': '''
while [ $# -gt 0 ]; do
  case "$1" in
    -exportPath) mkdir -p "$2/Gallery.app" ;;
    -derivedDataPath) mkdir -p "$2/Build/Products/Release/Gallery.app" ;;
  esac
  shift
done''',
    'codesign': '',
    'ditto': 'cp -R "$1" "$2"',
    'hdiutil': 'for last; do :; done; echo image > "$last"',
    'xcrun': '''
case "$1 $2" in
  "notarytool submit") echo "{\\"id\\": \\"submission-1\\", \\"status\\": \\"$NOTARY_STATUS\\"}" ;;
  "notarytool log") echo "the notary log" ;;
  "stapler $FAIL") exit 65 ;;
esac''',
    'plutil': '''python3 -c 'import json, sys; print(json.load(open(sys.argv[2]))[sys.argv[1]])' "$2" "$6"''',
    'spctl': '[ "$FAIL" != gatekeeper ]',
    'shasum': 'echo "checksum  $3"',
}
CERTIFICATE = {'TEAM_ID': 'TEAM123456'}
NOTARY = {'NOTARY_KEY': '/nonexistent/notary.p8', 'NOTARY_KEY_ID': 'key', 'NOTARY_ISSUER': 'issuer'}
REQUIRED = {'REQUIRE_NOTARIZATION': '1'}


class MakeDMGTests(unittest.TestCase):
    def run_script(self, *settings, status='Accepted', fail=''):
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            tools = root / 'tools'
            tools.mkdir()
            for name, body in TOOLS.items():
                tool = tools / name
                tool.write_text(f'#!/usr/bin/env bash\necho "{name} $*" >> "$CALLS"\n{body}\n')
                tool.chmod(0o755)
            calls = root / 'calls'
            calls.touch()
            # Nothing of the caller's signing settings reaches the script.
            environment = {'PATH': f'{tools}{os.pathsep}{os.environ["PATH"]}', 'CALLS': str(calls),
                           'TMPDIR': directory, 'ROOT': str(root / 'checkout'), 'VERSION': '9.9.9',
                           'NOTARY_STATUS': status, 'FAIL': fail}
            for setting in settings:
                environment.update(setting)
            result = subprocess.run(['bash', str(SCRIPT)], env=environment, capture_output=True, text=True)
            # The checksum is written last: without it nothing is finished.
            finished = (root / 'checkout/build/SwiftMath-Gallery-9.9.9.dmg.sha256').exists()
            return result, calls.read_text(), finished

    def test_accepted_image_is_stapled_and_checked(self):
        result, calls, finished = self.run_script(CERTIFICATE, NOTARY, REQUIRED)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(finished)
        steps = ['codesign --sign Developer ID Application', 'xcrun notarytool submit', 'xcrun stapler staple',
                 'xcrun stapler validate', 'spctl --assess', 'shasum']
        positions = [calls.find(step) for step in steps]
        self.assertNotIn(-1, positions, calls)
        self.assertEqual(positions, sorted(positions), calls)

    def test_without_certificate_the_image_is_a_development_build(self):
        result, calls, finished = self.run_script()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(finished)
        self.assertIn('signed ad hoc', result.stdout)
        self.assertIn('CODE_SIGN_IDENTITY=- ', calls)
        self.assertNotIn('Developer ID', calls)
        self.assertNotIn('notarytool', calls)

    def test_required_notarization_needs_certificate_and_key(self):
        for settings in [(), (CERTIFICATE,), (NOTARY,)]:
            with self.subTest(settings=settings):
                result, calls, finished = self.run_script(REQUIRED, *settings)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn('REQUIRE_NOTARIZATION=1 needs TEAM_ID and NOTARY_KEY', result.stderr)
                self.assertFalse(finished)
                self.assertNotIn('notarytool', calls)

    def test_rejected_submission_fails_with_the_notary_log(self):
        for status in ['Invalid', 'Rejected', 'In Progress']:
            with self.subTest(status=status):
                result, calls, finished = self.run_script(CERTIFICATE, NOTARY, REQUIRED, status=status)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(f'notarization ended with status {status}', result.stderr)
                self.assertIn('the notary log', result.stderr)
                self.assertFalse(finished)
                self.assertNotIn('stapler', calls)

    def test_failed_stapling_or_gatekeeper_check_fails(self):
        for fail in ['staple', 'validate', 'gatekeeper']:
            with self.subTest(fail=fail):
                result, _, finished = self.run_script(CERTIFICATE, NOTARY, REQUIRED, fail=fail)
                self.assertNotEqual(result.returncode, 0)
                self.assertFalse(finished)


class WorkflowTests(unittest.TestCase):
    workflow = WORKFLOW.read_text()

    def test_only_a_notarized_image_is_attached(self):
        uploads = [step for step in re.split(r'\n      - ', self.workflow) if 'gh release upload' in step]
        self.assertEqual(len(uploads), 1)
        self.assertIn("if: inputs.attach && env.NOTARIZED == 'true'\n", uploads[0])
        self.assertIn('if [ "$NOTARIZED" = true ]; then export REQUIRE_NOTARIZATION=1; fi', self.workflow)

    def test_notarized_needs_every_credential(self):
        condition = re.search(r'^      NOTARIZED: (.+)$', self.workflow, re.M).group(1)
        for name in ['secrets.DEVELOPER_ID_CERTIFICATE', 'vars.APPLE_TEAM_ID', 'secrets.ASC_API_KEY',
                     'secrets.ASC_KEY_ID', 'secrets.ASC_ISSUER_ID']:
            self.assertIn(f"{name} != ''", condition)
        self.assertNotIn('||', condition)

    def test_runs_only_by_hand_and_attaches_only_when_asked(self):
        triggers = re.search(r'^on:\n((?:  .*\n)+)', self.workflow, re.M).group(1)
        self.assertEqual(re.findall(r'^  (\w+):', triggers, re.M), ['workflow_dispatch'])
        self.assertRegex(triggers, r'attach:\n(?: {8}.*\n)*? {8}default: false\n')


if __name__ == '__main__':
    unittest.main()
