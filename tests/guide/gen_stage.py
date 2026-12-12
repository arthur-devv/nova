#!/usr/bin/env python3
"""Build the staging tree the QML tests run in (called by run.sh).

usage: gen_stage.py STAGE_DIR
Copies the component, reference files (inbox or repository copies) and the
test-only stubs into a quickshell-shaped folder, and writes Defaults.js.
"""
import json
import os
import re
import shutil
import sys

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
import refs  # noqa: E402


def copy(src, dst):
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    shutil.copyfile(src, dst)


def main(stage):
    qs = os.path.join(refs.REPO, refs.QS)
    here = refs.HERE
    # component under test
    for name in ("GuidePanel.qml", "GuideLogic.js"):
        copy(os.path.join(qs, "guide", name), os.path.join(stage, "guide", name))
    copy(os.path.join(qs, "shell/PanelRegistry.js"), os.path.join(stage, "shell/PanelRegistry.js"))
    # existing Nova files to build on
    copy(refs.ref("SettingsEditorLogic.js"), os.path.join(stage, "settings/SettingsEditorLogic.js"))
    copy(refs.ref("Panel.qml"), os.path.join(stage, "premium/Panel.qml"))
    copy(refs.ref("PanelButton.qml"), os.path.join(stage, "premium/PanelButton.qml"))
    copy(refs.ref("MenuTheme.qml"), os.path.join(stage, "MenuTheme.qml"))
    # stubs
    stubs = os.path.join(here, "stubs")
    for base, _, files in os.walk(stubs):
        for f in files:
            src = os.path.join(base, f)
            rel = os.path.relpath(src, stubs)
            if rel == "premium.qmldir":
                rel = "premium/qmldir"
            copy(src, os.path.join(stage, rel))
    # tests
    for f in os.listdir(here):
        if f.startswith("tst_") and f.endswith(".qml"):
            copy(os.path.join(here, f), os.path.join(stage, "tests", f))
    # data for the logic tests
    with open(refs.ref("default-settings.json"), encoding="utf-8") as fh:
        data = json.load(fh)
    reg = refs.inbox_registry()
    pattern = ""
    if reg:
        text = open(reg, encoding="utf-8").read()
        copy(reg, os.path.join(stage, "ref/PanelRegistry.js"))
        pattern = re.search(r"NAME_PATTERN = /(.*)/\n", text).group(1)
    with open(os.path.join(stage, "Defaults.js"), "w", encoding="utf-8") as fh:
        fh.write(".pragma library\nvar DATA = %s\n" % json.dumps(data))
        fh.write("var REGISTRY_PATTERN = %s\n" % json.dumps(pattern))
    with open(os.path.join(stage, "RefRegistry.js"), "w", encoding="utf-8") as fh:
        if reg:
            fh.write(".pragma library\n.import \"ref/PanelRegistry.js\" as R\n"
                     "function rows() { return JSON.stringify(R.PANELS) }\n")
        else:
            fh.write(".pragma library\nfunction rows() { return null }\n")


if __name__ == "__main__":
    main(sys.argv[1])
