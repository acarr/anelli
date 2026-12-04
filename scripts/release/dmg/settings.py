# dmgbuild settings for Anelli's DMG. scripts/release.rb runs, with dmgbuild pinned:
#
#   dmgbuild -s settings.py -D app=<the .app> -D art=<this folder> <volume name> <output.dmg>
#
# The window: the app on the left, Applications on the right, on background.png (and @2x, which
# dmgbuild joins into one HiDPI TIFF). No toolbar, sidebar or status bar. The icon places come
# from layout.json, the file background.swift draws the art from, so the icons sit on the art.
# layout.json's window size is the part under the title bar; Finder's window bounds include the
# bar. Icon places are icon centers, from the top left of that part. The volume icon is the
# app's own icon.

import json
import os.path

_app = defines["app"]  # noqa: F821 (dmgbuild provides `defines`)
_art = defines["art"]  # noqa: F821

with open(os.path.join(_art, "layout.json")) as _file:
    _layout = json.load(_file)
_window = _layout["window"]

format = "UDZO"
filesystem = "HFS+"

files = [_app]
symlinks = {"Applications": "/Applications"}
icon = os.path.join(_app, "Contents", "Resources", "AppIcon.icns")
background = os.path.join(_art, "background.png")

default_view = "icon-view"
window_rect = ((_window["x"], _window["y"]), (_window["width"], _window["height"] + _layout["titleBar"]))
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
show_icon_preview = False
show_item_info = False
arrange_by = None
label_pos = "bottom"
icon_size = _layout["iconSize"]
text_size = _layout["textSize"]
icon_locations = {
    os.path.basename(_app.rstrip("/")): (_layout["app"]["x"], _layout["app"]["y"]),
    "Applications": (_layout["applications"]["x"], _layout["applications"]["y"]),
}
