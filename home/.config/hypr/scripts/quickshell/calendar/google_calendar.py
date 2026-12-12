"""Read-only Google Calendar OAuth for the local desktop bar."""
import base64
import hashlib
import json
import os
import secrets
import subprocess
import tempfile
import time
import fcntl
from datetime import datetime, timedelta
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from urllib.parse import urlencode, urlsplit, parse_qs, quote
from urllib.request import Request, urlopen
from urllib.error import HTTPError
from zoneinfo import ZoneInfo

ROOT = Path.home() / '.config/quickshell-gcal'
CLIENT = ROOT / 'google-client.json'
TOKEN = ROOT / 'google-token.json'
SELECTION = ROOT / 'google-calendars.json'
SNAPSHOT = ROOT / 'google-events.json'
SCOPES = 'https://www.googleapis.com/auth/calendar.calendarlist.readonly https://www.googleapis.com/auth/calendar.events.readonly'

class CalendarError(Exception):
    pass


def read(path, default=None):
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return default


def save(path, value):
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=path.parent)
    try:
        with os.fdopen(fd, 'w') as fh:
            json.dump(value, fh)
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)


def connected():
    return bool(read(TOKEN, {}).get('refresh_token'))


def request(url, data=None, token=None):
    headers = {'Authorization': 'Bearer ' + token} if token else {}
    body = urlencode(data).encode() if data is not None else None
    try:
        with urlopen(Request(url, data=body, headers=headers), timeout=15) as response:
            return json.load(response)
    except HTTPError as exc:
        if exc.code in (400, 401):
            raise CalendarError('Google sign-in expired or was declined. Choose Reconnect Google.') from None
        if exc.code == 403:
            raise CalendarError('Google denied access. Enable the Calendar API and allow both read-only calendar permissions.') from None
        raise CalendarError('Google Calendar could not be reached. Try again shortly.') from None
    except (OSError, ValueError):
        raise CalendarError('Could not reach Google. Check your internet connection.') from None


def client():
    value = read(CLIENT, {}).get('installed', {})
    if not value.get('client_id', '').endswith('.apps.googleusercontent.com') or not value.get('client_secret'):
        raise CalendarError('Import a Google OAuth client JSON file for a Desktop app.')
    return value


def access_token():
    ROOT.mkdir(mode=0o700, parents=True, exist_ok=True)
    with open(ROOT / 'token.lock', 'a') as lock:
        os.chmod(ROOT / 'token.lock', 0o600)
        fcntl.flock(lock, fcntl.LOCK_EX)
        value = read(TOKEN, {})
        if value.get('access_token') and value.get('expires_at', 0) > time.time() + 60:
            return value['access_token']
        if not value.get('refresh_token'):
            raise CalendarError('Sign in with Google to connect your calendars.')
        c = client()
        fresh = request('https://oauth2.googleapis.com/token', {
            'grant_type': 'refresh_token', 'refresh_token': value['refresh_token'],
            'client_id': c['client_id'], 'client_secret': c['client_secret']})
        value.update(fresh)
        value['expires_at'] = time.time() + fresh.get('expires_in', 3600)
        save(TOKEN, value)
        return value['access_token']


def browse(url):
    subprocess.Popen(['xdg-open', url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def authorize():
    c = client()
    state = secrets.token_urlsafe(32)
    verifier = secrets.token_urlsafe(64)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b'=').decode()
    result = {}
    class Callback(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass
        def do_GET(self):
            parsed = urlsplit(self.path)
            query = parse_qs(parsed.query)
            valid = parsed.path == '/callback' and secrets.compare_digest(query.get('state', [''])[0], state)
            if valid:
                result.update(query)
            self.send_response(200 if valid else 400)
            self.send_header('Content-Type', 'text/plain; charset=utf-8')
            self.send_header('Cache-Control', 'no-store')
            self.end_headers()
            self.wfile.write(b'Return to your calendar bar to finish connecting.' if valid else b'Invalid sign-in response.')
    with HTTPServer(('127.0.0.1', 0), Callback) as server:
        server.timeout = 1
        redirect = f'http://127.0.0.1:{server.server_port}/callback'
        browse('https://accounts.google.com/o/oauth2/v2/auth?' + urlencode({
            'client_id': c['client_id'], 'redirect_uri': redirect, 'response_type': 'code',
            'scope': SCOPES, 'state': state, 'access_type': 'offline', 'prompt': 'consent',
            'code_challenge': challenge, 'code_challenge_method': 'S256'}))
        deadline = time.monotonic() + 300
        while not result and time.monotonic() < deadline:
            server.handle_request()
    if result.get('error') or not result.get('code'):
        raise CalendarError('Sign-in was cancelled or timed out. Click Sign in with Google to try again.')
    value = request('https://oauth2.googleapis.com/token', {
        'client_id': c['client_id'], 'client_secret': c['client_secret'],
        'code': result['code'][0], 'code_verifier': verifier, 'redirect_uri': redirect,
        'grant_type': 'authorization_code'})
    if not value.get('refresh_token') or not set(SCOPES.split()).issubset(set(value.get('scope', '').split())):
        raise CalendarError('Please sign in again and allow both read-only calendar permissions.')
    value['expires_at'] = time.time() + value.get('expires_in', 3600)
    save(TOKEN, value)
    save(SELECTION, {'all': True})
    save(SNAPSHOT, {})


def pages(path, params=None):
    params = dict(params or {})
    token = access_token()
    while True:
        page = request('https://www.googleapis.com/calendar/v3/' + path + '?' + urlencode(params), token=token)
        yield from page.get('items', [])
        if not page.get('nextPageToken'):
            break
        params['pageToken'] = page['nextPageToken']


def calendars():
    return [c for c in pages('users/me/calendarList', {'maxResults': 250, 'showHidden': 'true'})
            if not c.get('deleted') and c.get('accessRole') in ('owner', 'writer', 'reader')]


def choose(dialog):
    available = calendars()
    if not available:
        raise CalendarError('No readable calendars were found for this Google account.')
    existing = read(SELECTION, {'all': True})
    rows = []
    for i, c in enumerate(available):
        rows.extend(['TRUE' if existing.get('all') or c['id'] in existing.get('ids', []) else 'FALSE',
                     str(i), c.get('summaryOverride', c.get('summary', 'Calendar'))])
    result = dialog('--list', '--checklist', '--title=Choose your calendars', '--width=540', '--height=520',
        '--text=Choose calendars to show together, or include all calendars (including any you add later).',
        '--column=Show', '--column=Number', '--column=Calendar', '--hide-column=2', '--print-column=2',
        '--separator=|', '--ok-label=Save selection', '--cancel-label=Cancel', '--extra-button=Use all calendars', '--', *rows)
    if result.stdout.strip() == 'Use all calendars':
        save(SELECTION, {'all': True})
    elif result.returncode == 0:
        indices = [int(i) for i in result.stdout.strip().split('|') if i.isdigit()]
        save(SELECTION, {'all': False, 'ids': [available[i]['id'] for i in indices if i < len(available)]})
    else:
        return
    save(SNAPSHOT, {})


def collect(tz, force=False):
    selection = read(SELECTION, {'all': True})
    cached = read(SNAPSHOT, {})
    if not force and cached.get('selection') == selection and time.time() - cached.get('at', 0) < 300:
        return cached['events'], cached['errors'], cached['stale']
    events, errors = [], []
    now = datetime.now(tz)
    try:
        available = calendars()
        chosen = [c for c in available if selection.get('all') or c['id'] in selection.get('ids', [])]
        for c in chosen:
            try:
                items = pages('calendars/' + quote(c['id'], safe='') + '/events', {
                    'timeMin': (now - timedelta(days=31)).isoformat(), 'timeMax': (now + timedelta(days=62)).isoformat(),
                    'singleEvents': 'true', 'orderBy': 'startTime', 'maxResults': 2500})
                for e in items:
                    if e.get('status') == 'cancelled' or not e.get('start') or not e.get('end'):
                        continue
                    def dt(part):
                        if 'dateTime' in part:
                            value = datetime.fromisoformat(part['dateTime'].replace('Z', '+00:00'))
                            if value.tzinfo is None:
                                value = value.replace(tzinfo=ZoneInfo(part.get('timeZone', c.get('timeZone', 'UTC'))))
                            return value.astimezone(tz)
                        return datetime.combine(datetime.fromisoformat(part['date']).date(), datetime.min.time(), tzinfo=tz)
                    events.append({'description': e.get('description', ''), 'summary': e.get('summary', '(no title)'), 'location': e.get('location', ''),
                        'start': dt(e['start']).isoformat(), 'end': dt(e['end']).isoformat(),
                        'allDay': 'date' in e['start'], 'calendar': c.get('summaryOverride', c.get('summary', 'Calendar')),
                        'calendarId': c['id']})
            except CalendarError as exc:
                errors.append(str(exc))
                # Keep saved events only for the selected calendar that failed.
                events.extend(e for e in cached.get('events', []) if e.get('calendarId') == c['id'])
    except CalendarError as exc:
        old = cached.get('events', []) if cached.get('selection') == selection else []
        return old, [str(exc)], bool(old)
    events.sort(key=lambda e: datetime.fromisoformat(e['start']))
    save(SNAPSHOT, {'at': time.time(), 'selection': selection, 'events': events, 'errors': errors, 'stale': bool(errors)})
    return events, errors, bool(errors)


def setup(dialog):
    try:
        if not CLIENT.exists():
            result = dialog('--question', '--title=One-time Google setup', '--width=560', '--no-markup',
                '--text=Google sign-in needs a Desktop app registration.\n\n'
                '1. Create a Google Cloud project and enable Google Calendar API.\n'
                '2. Set up Google Auth Platform. For a personal Gmail account choose External, and add your email as a test user.\n'
                '3. Under Clients, create a Desktop app and download its JSON file.\n\n'
                'Import that file here. After this setup, you can sign in and include all your calendars.',
                '--ok-label=Import JSON file', '--cancel-label=Cancel', '--extra-button=Open setup guide')
            if result.stdout.strip() == 'Open setup guide':
                browse('https://developers.google.com/workspace/calendar/api/quickstart/python#setup')
                return
            if result.returncode != 0:
                return
            result = dialog('--file-selection', '--title=Choose the downloaded Google Desktop app JSON', '--file-filter=JSON files | *.json')
            if result.returncode != 0:
                return
            config = read(Path(result.stdout.strip()), {})
            c = config.get('installed', {})
            if not c.get('client_id', '').endswith('.apps.googleusercontent.com') or not c.get('client_secret'):
                raise CalendarError('This is not a Desktop app client JSON file. Create a Desktop app client in Google Cloud.')
            # Only retain needed fields. All service endpoints are fixed in this module.
            save(CLIENT, {'installed': {'client_id': c['client_id'], 'client_secret': c['client_secret']}})
        authorize()
        choose(dialog)
        dialog('--info', '--title=Google Calendar connected', '--text=Your calendars are connected. Click the bar to see upcoming events or change your calendar selection.')
    except CalendarError as exc:
        dialog('--error', '--title=Google Calendar', '--no-markup', '--text=' + str(exc))
