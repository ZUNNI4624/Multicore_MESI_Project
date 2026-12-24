"""Local dashboard for predefined simulations."""
import json
import mimetypes
import os
from pathlib import Path
import re
import secrets
import shutil
import subprocess
import tempfile
import threading
import time
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
RUNTIME = HERE / '.runtime'
GENERATED = HERE / 'generated'
for folder in (RUNTIME, GENERATED):
    folder.mkdir(exist_ok=True)
PHASES = {
    'phase1': ['alu', 'register_file', 'control_unit', 'instruction_decoder',
               'instruction_fetch', 'instruction_memory', 'load_store_unit',
               'processor_core', 'dual_core_system', 'shared_main_memory'],
    'phase2': ['mesi_controller', 'private_cache', 'mesi_coherence'],
    'phase3': ['shared_bus', 'memory_controller', 'multicore_mesi_system',
               'dirty_busrdx_e2e', 'phase3_performance'],
}
TESTS = ['tb_' + name for group in PHASES.values() for name in group]
COMMANDS = {key: ['tb_' + n for n in names] for key, names in PHASES.items()}
COMMANDS.update(all=TESTS, compile=['integrated_top'], system=['tb_multicore_mesi_system'],
                dirty=['tb_dirty_busrdx_e2e'], benchmark=['tb_phase3_performance'],
                coherence=['tb_mesi_coherence'], trace=['tb_multicore_mesi_system'],
                trace_dirty=['tb_dirty_busrdx_e2e'])
MODES = {'system': 'tb_multicore_mesi_system', 'dirty': 'tb_dirty_busrdx_e2e',
         'coherence': 'tb_mesi_coherence', 'benchmark': 'tb_phase3_performance'}
TRACE_WAVES = {'tb_multicore_mesi_system': 'multicore_mesi_system.vcd',
               'tb_dirty_busrdx_e2e': 'dirty_busrdx_e2e.vcd',
               'tb_mesi_coherence': 'mesi_coherence_trace.vcd',
               'tb_phase3_performance': 'performance_dual_trace.vcd'}
for mode, top in MODES.items():
    COMMANDS['compile_' + mode] = [top]
COMMANDS['compile_all'] = TESTS
TOKEN = secrets.token_urlsafe(32)
LOCK = threading.Lock()
STATE = {'running': False, 'action': None, 'results': [], 'frames': [], 'events': [],
         'traceSource': None, 'error': ''}
STATE_LOCK = threading.Lock()


def tool(name):
    exe = name + ('.exe' if os.name == 'nt' else '')
    known = Path('C:/msys64/ucrt64/bin') / exe
    return str(known) if known.is_file() else shutil.which(name)


def environment(work):
    env = os.environ.copy()
    if os.name == 'nt':
        env['PATH'] = os.pathsep.join(['C:\\msys64\\ucrt64\\bin',
                                      str(Path(os.environ.get('SystemRoot', 'C:/Windows')) / 'System32'),
                                      os.environ.get('SystemRoot', 'C:/Windows')])
    env['TEMP'] = env['TMP'] = str(work)
    return env


def parse_trace(output):
    frames, events, by_cycle = [], [], {}
    for line in output.splitlines():
        if not line.startswith('DASH|'):
            continue
        p = line.split('|')
        try:
            if p[1] == 'F' and len(p) == 10:
                f = dict(cycle=int(p[2]), time=int(p[3]), pc=p[4:6],
                         coreState=[int(p[6]), int(p[7])], focus=[int(p[8]), int(p[9])],
                         lines=[[], []])
                frames.append(f)
                by_cycle[f['cycle']] = f
            elif p[1] == 'C' and len(p) == 9:
                f = by_cycle.get(int(p[2]))
                if f is not None:
                    core, index = int(p[3]), int(p[4])
                    f['lines'][core].append(dict(index=index, state=p[5], valid=p[6] == '1',
                                                address=p[7][-4:], data=p[8]))
            elif p[1] == 'B':
                events.append(dict(kind='bus', cycle=int(p[2]), core=int(p[3]), type=p[4], address=p[5],
                                   hit=[p[6], p[7]]))
            elif p[1] == 'W':
                events.append(dict(kind='writeback', cycle=int(p[2]), address=p[3], data=p[4]))
            elif p[1] == 'A':
                events.append(dict(kind='cache', cycle=int(p[2]), core=int(p[3]), write=p[4],
                                   address=p[5], data=p[6], hit=p[7]))
            elif p[1] == 'M':
                events.append(dict(kind='memory', cycle=int(p[2]), core=int(p[3]), write=p[4], address=p[5], data=p[6]))
        except (ValueError, IndexError):
            continue
    return frames, events


def execute(args, work):
    try:
        p = subprocess.run(args, cwd=work, env=environment(work), stdout=subprocess.PIPE,
                           stderr=subprocess.STDOUT, text=True, errors='replace', timeout=120)
        return p.returncode, p.stdout
    except (OSError, subprocess.TimeoutExpired) as exc:
        return -1, str(exc)


def run_job(action):
    global STATE
    try:
        compiler, vvp = tool('iverilog'), tool('vvp')
        if not compiler or (action != 'compile' and not vvp):
            raise RuntimeError('Icarus Verilog or VVP was not found. Install UCRT64 Icarus or check C:/msys64/ucrt64/bin.')
        sources = [str(p) for d in ('processor', 'cache', 'bus', 'memory') for p in sorted((ROOT / d).glob('*.v'))]
        with tempfile.TemporaryDirectory(dir=RUNTIME) as tmp:
            work = Path(tmp)
            (work / 'waveforms').mkdir()
            for top in COMMANDS[action]:
                compiling = action == 'compile' or action.startswith('compile_')
                trace = top in MODES.values() and not compiling
                target = str(work / (top + '.vvp'))
                args = [compiler, '-g2001', '-s', 'multicore_mesi_system' if top == 'integrated_top' else top,
                        '-o', target]
                if trace:
                    args += ['-s', 'dashboard_monitor']
                    if top == 'tb_dirty_busrdx_e2e':
                        args.append('-DDASH_DIRTY')
                    elif top == 'tb_mesi_coherence':
                        args.append('-DDASH_COHERENCE')
                    elif top == 'tb_phase3_performance':
                        args.append('-DDASH_BENCH')
                if top != 'integrated_top':
                    args.append(str(ROOT / 'testbenches' / (top + '.v')))
                args.extend(sources)
                if trace:
                    args.append(str(HERE / 'trace_monitor.v'))
                with STATE_LOCK:
                    STATE.update(stage='Compiling', current=top)
                code, output = execute(args, work)
                result = dict(name=top, compileCode=code, compileOutput=output, executionCode=None,
                              output='', passed=None, failed=None, status='Compile failed')
                if code == 0 and Path(target).is_file():
                    result['status'] = 'Compiled'
                    if not compiling:
                        with STATE_LOCK:
                            STATE.update(stage='Simulating', current=top)
                        run_args = [vvp, target] + (['+dump'] if trace and top in
                                                   ('tb_multicore_mesi_system', 'tb_dirty_busrdx_e2e')
                                                  else ['+dashdump'] if trace else [])
                        rc, out = execute(run_args, work)
                        result.update(executionCode=rc, output='\n'.join(
                            line for line in out.splitlines() if not line.startswith('DASH|')))
                        match = re.search(r'summary:\s*(\d+) run,\s*(\d+) passed,\s*(\d+) failed', out, re.I)
                        if match:
                            result.update(passed=int(match[2]), failed=int(match[3]))
                        ok = rc == 0 and match is not None and int(match[3]) == 0 and 'OVERALL: PASS' in out
                        result['status'] = 'Passed' if ok else 'Simulation failed'
                        if trace and rc == 0:
                            frames, events = parse_trace(out)
                            with STATE_LOCK:
                                STATE.update(frames=frames, events=events, traceSource=top)
                            f = work / 'waveforms' / TRACE_WAVES[top]
                            if f.is_file():
                                shutil.copyfile(f, GENERATED / f.name)
                                with STATE_LOCK:
                                    STATE['wave'] = 'dashboard/' + f.name
                        if top == 'tb_phase3_performance' and ok:
                            m = re.search(r'Single-core cycles=(\d+); dual-core cycles=(\d+); measured speedup=([\d.]+)', out)
                            if m and int(m[2]):
                                result['benchmark'] = dict(single=int(m[1]), dual=int(m[2]), speedup=int(m[1]) / int(m[2]),
                                                           stats=[s for s in out.splitlines() if 'cache H/M:' in s])
                elif code == 0:
                    result['compileOutput'] += '\nCompiler did not create the expected output.'
                with STATE_LOCK:
                    STATE['results'].append(result)
    except Exception as exc:
        with STATE_LOCK:
            STATE['error'] = str(exc)
    finally:
        with STATE_LOCK:
            STATE.update(running=False, stage='Idle', current=None)
        LOCK.release()


class Handler(BaseHTTPRequestHandler):
    def send(self, code, data, content_type='application/json'):
        body = data if isinstance(data, bytes) else json.dumps(data).encode()
        self.send_response(code)
        self.send_header('Content-Type', content_type)
        self.send_header('Content-Length', str(len(body)))
        self.send_header('Cache-Control', 'no-store')
        self.send_header('X-Content-Type-Options', 'nosniff')
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        path = urlparse(self.path).path
        if path == '/api/info':
            self.send(200, dict(token=TOKEN, phases=PHASES, tools={n: tool(n) for n in ('iverilog', 'vvp')}))
        elif path == '/api/state':
            with STATE_LOCK:
                self.send(200, STATE)
        elif path in ('/', '/style.css', '/app.js'):
            file = HERE / ('index.html' if path == '/' else path[1:])
            self.send(200, file.read_bytes(), mimetypes.guess_type(file)[0] or 'text/plain')
        else:
            self.send(404, {'error': 'Not found'})

    def do_POST(self):
        if self.headers.get('X-Dashboard-Token') != TOKEN:
            self.send(403, {'error': 'Invalid dashboard token'})
            return
        try:
            size = int(self.headers.get('Content-Length', '0'))
            if size > 4096:
                raise ValueError('Request too large')
            data = json.loads(self.rfile.read(size))
            if self.path == '/api/run':
                action = data.get('action')
                if action not in COMMANDS:
                    raise ValueError('Unknown simulation')
                if not LOCK.acquire(blocking=False):
                    self.send(409, {'error': 'A simulation is already running'})
                    return
                with STATE_LOCK:
                    STATE.update(running=True, action=action, results=[], frames=[], events=[], traceSource=None, wave=None, error='')
                threading.Thread(target=run_job, args=(action,), daemon=True).start()
                self.send(200, {'ok': True})
            elif self.path == '/api/reset':
                if not LOCK.acquire(blocking=False):
                    self.send(409, {'error': 'Wait for the current simulation to finish'})
                    return
                try:
                    with STATE_LOCK:
                        STATE.update(action=None, results=[], frames=[], events=[], traceSource=None,
                                     wave=None, error='', stage='Idle', current=None)
                finally:
                    LOCK.release()
                self.send(200, {'ok': True})
            else:
                self.send(404, {'error': 'Not found'})
        except (ValueError, OSError, TypeError) as exc:
            self.send(400, {'error': str(exc)})


if __name__ == '__main__':
    import argparse
    parser = argparse.ArgumentParser()
    parser.add_argument('--no-browser', action='store_true')
    parser.add_argument('--port', type=int, default=8765)
    options = parser.parse_args()
    server = ThreadingHTTPServer(('127.0.0.1', options.port), Handler)
    url = 'http://127.0.0.1:' + str(options.port)
    print('Dashboard running at ' + url, flush=True)
    if not options.no_browser:
        chrome_paths = [Path(os.environ.get(key, '')) / 'Google/Chrome/Application/chrome.exe'
                        for key in ('ProgramFiles', 'ProgramFiles(x86)', 'LOCALAPPDATA')]
        chrome = next((p for p in chrome_paths if p.is_file()), None)
        if chrome:
            subprocess.Popen([str(chrome), url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        else:
            webbrowser.open(url)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        server.server_close()
