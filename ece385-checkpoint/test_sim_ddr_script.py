"""exercise launch-script control flow with tcl stubs, not the vivado runtime."""
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

from test_scene_asset import fixture, RTL

ROOT = Path(__file__).resolve().parent


class SimulationScriptTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='ddr script test ')
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        for name in [*RTL, 'scene.svh', 'sim_ddr.tcl']:
            shutil.copy2(ROOT / name, self.root / name)
        self.fixture = self.root / 'build' / 'fixture'
        fixture(self.fixture)

    def run_script(self, existing=False):
        script = r'''
proc get_projects {args} {return $::existing}
proc get_filesets {name} {return $name}
proc create_project {name path args} {
    if {$name ne "ddr_sim" || [file exists $path]} {error "unsafe project creation"}
    file mkdir $path
    puts "PROJECT $path"
}
proc set_property {args} {
    if {[lindex $args 0] eq "-dict"} {
        set options [dict get [lindex $args 1] xsim.simulate.xsim.more_options]
        foreach {flag value} $options {
            if {$flag ne "-testplusarg"} {error "broken simulator arguments"}
            set path [string range $value [expr {[string first = $value]+1}] end]
            if {![file isfile $path]} {error "broken fixture path: $path"}
        }
    }
}
proc add_files {path} {
    if {![file isfile $path]} {error "missing source"}
}
proc update_compile_order {args} {}
proc launch_simulation {} {puts "LAUNCH"}
if {[catch {source sim_ddr.tcl} message]} {
    puts stderr $message
    exit 1
}
'''
        return subprocess.run(['tclsh'], cwd=self.root,
                              input=f'set existing {"open_project" if existing else "{}"}\n' + script,
                              text=True, capture_output=True)

    def test_valid_fixture_and_space_in_path(self):
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('LAUNCH', result.stdout)
        self.assertIn('PROJECT', result.stdout)

    def test_missing_fixture(self):
        (self.fixture / 'pixels.hex').unlink()
        result = self.run_script()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('missing or unreadable fixture', result.stderr)
        self.assertNotIn('PROJECT', result.stdout)

    def test_wrong_fixture_size(self):
        (self.fixture / 'stats.hex').write_text('00000000\n')
        self.assertIn('invalid fixture size', self.run_script().stderr)

    def test_invalid_hex(self):
        (self.fixture / 'stats.hex').write_text('xxxxxxxx\n' * 8)
        self.assertIn('invalid hex word', self.run_script().stderr)

    def test_wrong_frame_count(self):
        path = self.fixture / 'scene_asset.hex'
        words = path.read_text().splitlines()
        words[1] = '00000708'
        path.write_text('\n'.join(words) + '\n')
        self.assertIn('four-frame simulation fixture', self.run_script().stderr)

    def test_missing_include(self):
        (self.root / 'scene.svh').unlink()
        self.assertIn('missing source: scene.svh', self.run_script().stderr)

    def test_existing_project(self):
        result = self.run_script(existing=True)
        self.assertIn('fresh vivado session', result.stderr)
        self.assertNotIn('PROJECT', result.stdout)


if __name__ == '__main__':
    unittest.main()
