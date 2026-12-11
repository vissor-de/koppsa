# dmgbuild settings for the Koppsa DMG (scripts/release.sh; design/app/52-Install-DMG.dc.html, audit row A119).
# dmgbuild writes the .DS_Store (window size, icon positions, background) with its ds_store and mac_alias
# packages: no Finder window is opened. release.sh passes the values below with -D name=value.
import json
import os

app = defines["app"]  # noqa: F821  (dmgbuild provides `defines`)
background_folder = defines["background"]  # noqa: F821
with open(os.path.join(background_folder, "layout.json")) as f:
    layout = json.load(f)

# Read-only, zlib compressed.
format = "UDZO"
filesystem = "HFS+"
size = None

files = [app]
symlinks = {"Applications": "/Applications"}

# background.png and background@2x.png: dmgbuild joins them into one HiDPI TIFF.
background = os.path.join(background_folder, "background.png")

window_w, window_h = layout["window"]
window_rect = ((200, 120), (window_w, window_h))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
show_icon_preview = False
show_item_info = False
include_icon_view_settings = True
include_list_view_settings = False

arrange_by = None
label_pos = "bottom"
icon_size = layout["iconSize"]
text_size = layout["textSize"]
icon_locations = {
    "Koppsa.app": tuple(layout["app"]),
    "Applications": tuple(layout["applications"]),
}
