#!/usr/bin/python3
"""Read and change the default apps used by xdg-open (~/.config/mimeapps.list).

  default_apps.py list               print every category as JSON
  default_apps.py set CATEGORY APP   make APP (a desktop file id) the default
                                     for every type in CATEGORY it supports,
                                     then print the new list
"""
import json
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

from gi.repository import Gio, GLib

try:
    from gi.repository import GioUnix
    DesktopAppInfo = GioUnix.DesktopAppInfo
except (ImportError, AttributeError):  # older GLib
    DesktopAppInfo = Gio.DesktopAppInfo

# The first type of a category decides which apps are offered and which one is
# shown as the current default.
CATEGORIES = {
    "browser": ["x-scheme-handler/https", "x-scheme-handler/http", "text/html", "application/xhtml+xml"],
    "email": ["x-scheme-handler/mailto", "message/rfc822"],
    "files": ["inode/directory"],
    "images": [
        "image/png", "image/jpeg", "image/webp", "image/gif", "image/bmp", "image/tiff", "image/svg+xml",
        "image/avif", "image/heif", "image/heic", "image/jxl", "image/x-icon", "image/vnd.microsoft.icon",
    ],
    "video": [
        "video/mp4", "video/x-matroska", "video/webm", "video/quicktime", "video/x-msvideo", "video/vnd.avi",
        "video/mpeg", "video/ogg", "video/x-flv", "video/x-ms-wmv", "video/3gpp", "video/mp2t",
    ],
    "music": [
        "audio/mpeg", "audio/flac", "audio/ogg", "audio/x-vorbis+ogg", "audio/x-opus+ogg", "audio/mp4",
        "audio/aac", "audio/x-wav", "audio/vnd.wave", "audio/x-ms-wma", "audio/webm", "audio/x-matroska",
    ],
    "pdf": ["application/pdf"],
    "text": [
        "text/plain", "text/markdown", "text/x-log", "text/css", "text/x-python", "text/x-lua", "text/x-csrc",
        "text/x-chdr", "text/x-c++src", "text/x-qml", "text/x-java", "text/rust", "text/javascript",
        "application/javascript", "application/json", "application/xml", "application/yaml",
        "application/x-yaml", "application/toml", "application/x-shellscript",
    ],
    "documents": [
        "application/vnd.openxmlformats-officedocument.wordprocessingml.document", "application/msword",
        "application/vnd.oasis.opendocument.text", "application/rtf",
    ],
    "spreadsheets": [
        "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", "application/vnd.ms-excel",
        "application/vnd.oasis.opendocument.spreadsheet", "text/csv",
    ],
    "presentations": [
        "application/vnd.openxmlformats-officedocument.presentationml.presentation",
        "application/vnd.ms-powerpoint", "application/vnd.oasis.opendocument.presentation",
    ],
    "archives": [
        "application/zip", "application/x-7z-compressed", "application/vnd.rar", "application/x-rar",
        "application/x-tar", "application/x-compressed-tar", "application/x-bzip2-compressed-tar",
        "application/x-xz-compressed-tar", "application/x-zstd-compressed-tar", "application/gzip",
    ],
    "torrents": ["x-scheme-handler/magnet", "application/x-bittorrent"],
}


def supporting(category, mime):
    """Apps that can open `mime`, by id. Source code types count as plain text."""
    get = Gio.AppInfo.get_all_for_type if category == "text" else Gio.AppInfo.get_recommended_for_type
    return {app.get_id(): app for app in get(mime) if app.get_id()}


def current(mime):
    app = Gio.AppInfo.get_default_for_type(mime, False)
    return app if app and app.get_id() else None


def is_set(mime):
    """Whether the user has picked an app for `mime`."""
    keyfile = GLib.KeyFile()
    try:
        keyfile.load_from_file(f"{GLib.get_user_config_dir()}/mimeapps.list", GLib.KeyFileFlags.NONE)
        ids = keyfile.get_string_list("Default Applications", mime)
    except GLib.Error:
        return False
    app = current(mime)
    return app is not None and app.get_id() in ids


def current_for_xdg_open(mime):
    """The app xdg-open uses. Without a default set by the user, xdg-mime and
    GLib can pick different apps, so ask xdg-mime (slow, so only then)."""
    if is_set(mime):
        return current(mime)
    try:
        result = subprocess.run(["xdg-mime", "query", "default", mime], capture_output=True, text=True, timeout=5)
        if result.stdout.strip():
            return DesktopAppInfo.new(result.stdout.strip())
    except (OSError, subprocess.TimeoutExpired, TypeError):  # TypeError: app is gone
        pass
    return current(mime)


def is_file_manager(app):
    return "FileManager" in (app.get_categories() or "").split(";")


def describe(category, mimes, default):
    default_id = default.get_id() if default else ""

    apps = {i: a for i, a in supporting(category, mimes[0]).items() if a.should_show()}
    if category == "files":  # editors and viewers also claim folders
        apps = {i: a for i, a in apps.items() if is_file_manager(a)} or apps
    if default:
        apps[default_id] = default

    names = [app.get_display_name() for app in apps.values()]
    options = []
    for app_id, app in apps.items():
        name = app.get_display_name()
        if names.count(name) > 1:
            name = f"{name} ({app_id.removesuffix('.desktop')})"
        options.append({"displayName": name, "value": app_id})
    options.sort(key=lambda option: option["displayName"].casefold())

    # Types the default app could open, but that go to a different app
    others = []
    for mime in mimes[1:]:
        app = current(mime)
        if app and app.get_id() != default_id and default_id in supporting(category, mime):
            if app.get_display_name() not in others:
                others.append(app.get_display_name())

    return {"current": default_id, "options": options, "others": others}


def list_all():
    with ThreadPoolExecutor() as pool:
        defaults = pool.map(current_for_xdg_open, [mimes[0] for mimes in CATEGORIES.values()])
    return {
        category: describe(category, mimes, default)
        for (category, mimes), default in zip(CATEGORIES.items(), defaults)
    }


def set_default(category, app_id):
    mimes = CATEGORIES[category]
    if app_id not in supporting(category, mimes[0]):
        sys.exit(f"{app_id} cannot open {mimes[0]}")
    for mime in mimes:
        app = supporting(category, mime).get(app_id)
        if app:
            app.set_as_default_for_type(mime)
    now = current(mimes[0])
    if not now or now.get_id() != app_id:
        sys.exit(f"{mimes[0]} still opens with {now.get_id() if now else 'nothing'}")


def main(args):
    if len(args) == 3 and args[0] == "set" and args[1] in CATEGORIES:
        set_default(args[1], args[2])
    elif args != ["list"]:
        sys.exit(__doc__)
    print(json.dumps(list_all()))


if __name__ == "__main__":
    main(sys.argv[1:])
