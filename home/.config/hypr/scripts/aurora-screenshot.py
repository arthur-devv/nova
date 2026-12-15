#!/usr/bin/env python3
"""Capture feedback, clipboard delivery and screenshot review actions."""
import datetime
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(os.environ.get('AURORA_CONFIG_ROOT', str(Path.home() / '.config/hypr')))
CACHE = Path(os.environ.get('AURORA_SCREENSHOT_CACHE', str(Path.home() / '.cache/quickshell/screenshot/review')))
PREF = ROOT / 'aurora-screenshot.json'

def prefs():
    try:
        data = json.loads(PREF.read_text())
        folder = data['saveFolder']
        if isinstance(folder, str) and Path(folder).is_absolute():
            return {'saveFolder': folder}
    except (OSError, ValueError, KeyError, TypeError):
        pass
    return {'saveFolder': str(Path.home() / 'Pictures/Screenshots')}

def write_json(path, data):
    fd, name = tempfile.mkstemp(dir=path.parent)
    try:
        with os.fdopen(fd, 'w') as f:
            json.dump(data, f)
        os.replace(name, path)
    finally:
        Path(name).unlink(missing_ok=True)

def remember(folder):
    folder = Path(folder).expanduser()
    if not folder.is_absolute():
        raise ValueError('Choose a full folder path')
    folder.mkdir(parents=True, exist_ok=True)
    write_json(PREF, {'saveFolder': str(folder)})
    return folder

def source(path):
    value = Path(path).resolve()
    if value.parent != CACHE.resolve() or not value.is_file() or value.suffix != '.png':
        raise ValueError('Capture not available')
    with value.open('rb') as f:
        if f.read(8) != b'\x89PNG\r\n\x1a\n':
            raise ValueError('Capture is not a PNG image')
    return value

def receipt(path):
    return path.with_suffix('.json')

def capture_state(path):
    try:
        data = json.loads(receipt(path).read_text())
        return {'copied': data.get('copied') is True, 'copyError': data.get('copyError', '')}
    except (OSError, ValueError, AttributeError):
        return {'copied': False, 'copyError': ''}

def copy_image(path):
    with path.open('rb') as image:
        subprocess.run(['wl-copy', '--type', 'image/png'], stdin=image, check=True, timeout=5)

def copy_capture(path):
    try:
        copy_image(path)
        data = {'copied': True, 'copyError': '', 'message': 'Screenshot copied — ready to paste'}
    except (OSError, subprocess.SubprocessError):
        data = {'copied': False, 'copyError': 'The capture is ready, but copying failed. Choose Copy to retry.'}
        data['error'] = data['copyError']
    write_json(receipt(path), {**data, 'copiedAt': datetime.datetime.now().isoformat()})
    return data

def destination(folder):
    return folder / ('Screenshot_' + datetime.datetime.now().strftime('%Y-%m-%d_%H-%M-%S_%f') + '.png')

def main(args):
    action = args[0]
    if action == 'state':
        data = prefs()
        if len(args) > 1 and args[1]:
            data.update(capture_state(source(args[1])))
        return data
    if action == 'folder':
        return {'saveFolder': str(remember(args[1])), 'message': 'Screenshot folder saved'}
    if action in ('monitor', 'region'):
        if action == 'region':
            selection = subprocess.run(
                ['slurp', '-d', '-b', '#000000b3', '-s', '#00000000', '-c', '#9db2e0ff'], stdin=subprocess.DEVNULL,
                capture_output=True, text=True)
            if selection.returncode:
                if selection.returncode == 1 and selection.stderr.strip().lower() in ('', 'selection cancelled'):
                    return {'cancelled': True}
                return {'error': 'Could not start the screenshot selector.'}
            geometry = selection.stdout.strip()
            if not geometry:
                return {'cancelled': True}
            options = ['-g', geometry]
        else:
            monitors = json.loads(subprocess.check_output(['hyprctl', 'monitors', '-j'], timeout=3))
            monitor = next((m['name'] for m in monitors if m.get('focused')), None)
            if not monitor:
                raise ValueError('No active monitor')
            options = ['-o', monitor]
        folder = Path(prefs()['saveFolder'])
        folder.mkdir(parents=True, exist_ok=True)
        target = destination(folder)
        try:
            subprocess.run(['grim', *options, str(target)], check=True, timeout=10)
        except (OSError, subprocess.SubprocessError):
            target.unlink(missing_ok=True)
            return {'error': 'Could not capture the selected area.' if action == 'region' else 'Could not capture the active monitor.'}
        try:
            copy_image(target)
            return {'copied': True, 'saved': str(target), 'message': 'Saved and copied — ready to paste'}
        except (OSError, subprocess.SubprocessError):
            return {'copied': False, 'saved': str(target), 'error': 'Screenshot saved, but copying failed. The image is in your screenshot folder.'}
    path = source(args[1])
    if action in ('capture', 'copy'):
        return copy_capture(path)
    if action not in ('save', 'annotate'):
        raise ValueError('Unknown screenshot action')
    folder = remember(args[2]) if len(args) > 2 and args[2] else Path(prefs()['saveFolder'])
    folder.mkdir(parents=True, exist_ok=True)
    target = destination(folder)
    if action == 'save':
        shutil.copyfile(path, target)
        return {'message': 'Screenshot saved', 'saved': str(target)}
    subprocess.Popen(['satty', '--filename', str(path), '--output-filename', str(target),
        '--initial-tool', 'arrow', '--copy-command', 'wl-copy --type image/png', '--auto-copy',
        '--font-family', 'Inter'], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL, start_new_session=True)
    return {'message': 'Annotation editor opened. Edits copy automatically.', 'editorOpened': True}

if __name__ == '__main__':
    try:
        result = main(sys.argv[1:])
    except Exception:
        result = {'error': 'Could not complete the screenshot action. Check the capture and folder, then try again.'}
    print(json.dumps(result))
    sys.exit(1 if result.get('error') else 0)
