import configparser, json, os, re, shutil, subprocess, sys, tarfile, tempfile, unittest
from pathlib import Path
from string import Template

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
TPL = REPO / 'home/.config/matugen/templates'
INBOX = Path('/mission/inbox')
SCRIPTS = REPO / 'home/.config/hypr/scripts'
QS = SCRIPTS / 'quickshell'


def pick(inbox_name, repo_path):
    p = INBOX / inbox_name
    return p if INBOX.exists() and p.exists() else repo_path

AURORA = pick('aurora_theme.py', SCRIPTS / 'aurora_theme.py')
THEME = pick('aurora-theme.json', QS / 'aurora-theme.json')
MENU = pick('desktop-menu.json', REPO / 'defaults/hypr/desktop-menu.json')
EXISTING_TAR = pick('existing-templates.tar', REPO / 'existing-templates.tar')

sys.path.insert(0, str(AURORA.parent))
import importlib.util
_spec = importlib.util.spec_from_file_location('aurora_theme', AURORA)
aurora = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(aurora)

NEW = ['gtk.css.template', 'qtct.conf.template', 'qt-style.qss.template']
FIXED = ['nvim-colors.lua.template', 'cava-colors.ini.template']
HEX = re.compile(r'^#[0-9a-f]{6}$')
THEME_DATA = json.loads(Path(THEME).read_text())
MENU_DATA = json.loads(Path(MENU).read_text())


def ctx(**menu):
    m = dict(MENU_DATA); m.update(menu)
    return aurora.context(THEME_DATA, m)

def render(name, **menu):
    return Template((TPL / name).read_text()).substitute(ctx(**menu))

def gtk_colors(**menu):
    out = {}
    for line in render('gtk.css.template', **menu).splitlines():
        m = re.fullmatch(r'@define-color (\w+) (\S+);', line)
        if m: out.setdefault(m[1], []).append(m[2])
    return out

def qt_lists(**menu):
    cp = configparser.ConfigParser(); cp.read_string(render('qtct.conf.template', **menu))
    return {k: [x.strip() for x in cp['ColorScheme'][k + '_colors'].split(',')] for k in ('active', 'disabled', 'inactive')}

ROLES = ['WindowText','Button','Light','Midlight','Dark','Mid','Text','BrightText','ButtonText','Base','Window','Shadow','Highlight','HighlightedText','Link','LinkVisited','AlternateBase','NoRole','ToolTipBase','ToolTipText','PlaceholderText']

class T(unittest.TestCase):
    def setUp(self):
        self.c = ctx()

    def test_AT01_substitute(self):
        for menu in ({}, {'highContrast': True, 'reducedMotion': True}):
            for n in NEW:
                render(n, **menu)
            for n in FIXED:
                self.assertNotIn('$', (TPL / n).read_text())

    def test_AT02_gtk(self):
        g = gtk_colors(); c = self.c
        required = '''accent_color accent_bg_color accent_fg_color destructive_color destructive_bg_color destructive_fg_color success_color warning_color error_color window_bg_color window_fg_color view_bg_color view_fg_color headerbar_bg_color headerbar_fg_color headerbar_backdrop_color headerbar_border_color card_bg_color card_fg_color dialog_bg_color dialog_fg_color popover_bg_color popover_fg_color sidebar_bg_color sidebar_fg_color borders theme_bg_color theme_fg_color theme_base_color theme_text_color theme_selected_bg_color theme_selected_fg_color insensitive_bg_color insensitive_fg_color unfocused_bg_color unfocused_fg_color unfocused_base_color unfocused_text_color unfocused_selected_bg_color unfocused_selected_fg_color'''.split()
        self.assertEqual(sorted(g), sorted(required))
        for k, v in g.items():
            self.assertEqual(len(v), 1, k); self.assertRegex(v[0], HEX, k)
        for k, role in {'window_bg_color': 'base', 'view_bg_color': 'crust', 'accent_bg_color': 'blue', 'accent_fg_color': 'onAccent',
                        'theme_selected_bg_color': 'blue', 'unfocused_selected_bg_color': 'selection', 'borders': 'border',
                        'headerbar_bg_color': 'mantle', 'card_bg_color': 'surface0', 'error_color': 'red', 'success_color': 'green', 'warning_color': 'yellow'}.items():
            self.assertEqual(g[k][0], c[role], k)

    def test_AT03_qt(self):
        q = qt_lists(); c = self.c
        for name, l in q.items():
            self.assertEqual(len(l), 21, name)
            for x in l: self.assertRegex(x, HEX)
        i = ROLES.index
        a = q['active']
        self.assertEqual((a[i('Window')], a[i('Base')], a[i('Highlight')], a[i('HighlightedText')]), (c['base'], c['crust'], c['blue'], c['onAccent']))
        self.assertEqual(q['disabled'][i('Text')], c['overlay0'])
        self.assertEqual(q['inactive'][i('Highlight')], c['selection'])

    def test_AT04_qss(self):
        s = render('qt-style.qss.template'); c = self.c
        self.assertEqual(s.count('{'), s.count('}'))
        for sel in ('QMenu', 'QToolTip', 'QScrollBar', 'QPushButton'): self.assertRegex(s, r'(?m)^%s[ :{]' % sel)
        self.assertIn('border-radius: %spx' % c['radiusControl'], s)
        for v in (c['surface0'], c['border'], c['selection'], c['surface2'], c['overlay0'], c['blue'], c['onAccent']):
            self.assertIn(v, s)
        self.assertIn('width: 8px', s); self.assertIn('"%s"' % c['fontFamily'], s)

    def test_AT05_lua(self):
        p = TPL / 'nvim-colors.lua.template'; t = p.read_text()
        self.assertNotIn('$', t)
        for k, v in THEME_DATA.items():
            if isinstance(v, str): self.assertRegex(t, r'\b%s = "%s"' % (k, re.escape(v)))
        if shutil.which('luac'):
            subprocess.run(['luac', '-p', str(p)], check=True)

    def test_AT06_cava(self):
        t = (TPL / 'cava-colors.ini.template').read_text(); self.assertNotIn('$', t)
        cp = configparser.ConfigParser(); cp.read_string(t)
        s = cp['color']; d = THEME_DATA
        un = lambda x: x.strip("'\"")
        self.assertEqual(s['background'], 'default')
        self.assertEqual(un(s['foreground']), d['blue'])
        self.assertEqual(s['gradient'], '1')
        self.assertEqual([un(s['gradient_color_%d' % n]) for n in (1, 2, 3)], [d['blue'], d['mauve'], d['pink']])

    def test_AT07_contrast(self):
        for menu in ({},):
            c = ctx(**menu); g = gtk_colors(**menu); q = qt_lists(**menu); i = ROLES.index
            pairs = []
            for bg in ('window_bg_color', 'view_bg_color', 'card_bg_color'):
                pairs.append((g[bg.replace('bg', 'fg')][0], g[bg][0]))
            pairs += [(g['accent_fg_color'][0], g['accent_bg_color'][0]),
                      (g['unfocused_selected_fg_color'][0], g['unfocused_selected_bg_color'][0])]
            a = q['active']
            for fg in ('WindowText', 'Text'):
                for bg in ('Window', 'Base', 'Button'): pairs.append((a[i(fg)], a[i(bg)]))
            pairs += [(a[i('HighlightedText')], a[i('Highlight')]),
                      (q['inactive'][i('HighlightedText')], q['inactive'][i('Highlight')])]
            for fg, bg in pairs:
                self.assertGreaterEqual(aurora.ratio(fg, bg), 4.5, (fg, bg))

    def test_AT09_gtk_only_defines(self):
        for line in (TPL / 'gtk.css.template').read_text().splitlines():
            if not line.strip() or line.startswith('/*') and line.endswith('*/'): continue
            self.assertRegex(line, r'^@define-color \w+ \$\{\w+\};$')
        css = render('gtk.css.template'); self.assertEqual(css.count('{'), css.count('}'))
        self.assertNotIn('{', re.sub(r'/\*.*?\*/', '', css))

    def test_AT10_lua_stub(self):
        lua = shutil.which('lua') or shutil.which('luajit')
        if not lua: self.skipTest('no lua')
        p = TPL / 'nvim-colors.lua.template'
        prog = ('local f=assert(loadfile(arg[1])); local r=f(); assert(type(r)=="table" and r.blue); '
                'local n=0; for _ in pairs(r) do n=n+1 end; print("keys "..n); '
                'local calls={}; vim={api={nvim_set_hl=function(ns,g,s) assert(ns==0 and type(s)=="table"); calls[#calls+1]=g end}}; '
                'f(); table.sort(calls); print(table.concat(calls,","))')
        out = subprocess.run([lua, '-e', prog.replace('arg[1]', json.dumps(str(p)))], capture_output=True, text=True, check=True).stdout.splitlines()
        want = sorted('Normal NormalFloat FloatBorder CursorLine Visual Search LineNr CursorLineNr StatusLine StatusLineNC Pmenu PmenuSel'.split())
        self.assertEqual(out[1].split(','), want)
        nstr = sum(isinstance(v, str) for v in THEME_DATA.values())
        self.assertEqual(out[0], 'keys %d' % nstr)

    def test_AT11_qt_ramp(self):
        q = qt_lists(); c = self.c; i = ROLES.index
        for l in q.values():
            self.assertEqual([l[i(r)] for r in ('Light', 'Midlight', 'Mid', 'Dark', 'Shadow')],
                             [c['surface2'], c['surface1'], c['surface0'], c['mantle'], c['crust']])
        d = q['disabled']
        for r in ('WindowText', 'Text', 'ButtonText', 'HighlightedText', 'PlaceholderText'): self.assertEqual(d[i(r)], c['overlay0'])
        self.assertEqual(d[i('Highlight')], c['surface1'])
        a, n = q['active'], q['inactive']
        self.assertEqual([x for k, x in enumerate(a) if k not in (i('Highlight'), i('HighlightedText'))],
                         [x for k, x in enumerate(n) if k not in (i('Highlight'), i('HighlightedText'))])
        self.assertEqual((n[i('Highlight')], n[i('HighlightedText')]), (c['selection'], c['text']))
        self.assertEqual((a[i('BrightText')], a[i('NoRole')], a[i('PlaceholderText')], a[i('LinkVisited')]), (c['red'], c['base'], c['subtext1'], c['mauve']))

    def test_AT08_full_outputs(self):
        with tempfile.TemporaryDirectory() as td:
            td = Path(td); home = td / 'home'; root = td / 'root'
            tpl = home / '.config/matugen/templates'; tpl.mkdir(parents=True)
            ex = td / 'ex'; ex.mkdir()
            if EXISTING_TAR.exists():  # sandbox: existing templates come from the inbox
                with tarfile.open(EXISTING_TAR) as tf: tf.extractall(ex, filter='data')
                for f in (ex / 'existing').iterdir(): shutil.copyfile(f, tpl / f.name)
            # in the repository, TPL already holds the existing templates too
            for f in TPL.iterdir(): shutil.copyfile(f, tpl / f.name)
            (root / 'scripts/quickshell').mkdir(parents=True)
            shutil.copyfile(THEME, root / 'scripts/quickshell/aurora-theme.json')
            shutil.copyfile(MENU, root / 'desktop-menu.json')
            (root / 'aurora-appearance.json').write_text(json.dumps({'borderWidth': 2, 'rounding': 10}))
            for menu in ({}, {'highContrast': True, 'reducedMotion': True}):
                m = dict(MENU_DATA); m.update(menu); (root / 'desktop-menu.json').write_text(json.dumps(m))
                out = aurora.outputs(root, home)
                for rel in ('.cache/matugen/colors-gtk.css', '.config/qt5ct/colors/matugen.conf', '.config/qt6ct/colors/matugen.conf',
                            '.config/qt5ct/qss/matugen-style.qss', '.config/qt6ct/qss/matugen-style.qss'):
                    self.assertTrue(out[home / rel].strip(), rel)

if __name__ == '__main__':
    unittest.main()
