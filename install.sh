#!/bin/sh
# Symlink theme targets into place. Usage: install.sh [-n] [target ...]
#   -n  dry run: print what would happen and change nothing
# With no targets, installs the defaults for this OS. Existing files are kept
# as <file>.bak-<timestamp>.
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
config=${XDG_CONFIG_HOME:-$HOME/.config}
stamp=$(date +%Y%m%d-%H%M%S)

# Targets installed by default on each OS.
case $(uname -s) in
    Linux) defaults="sway swaynag mako kanshi xdg-desktop-portal-wlr wob wlogout foot kitty glow doom herdr" ;;
    Darwin) defaults="kitty doom herdr" ;;
    *) defaults="" ;;
esac

# Where each target's files go. Add new targets here.
dest() {
    case $1 in
        sway | swaynag | mako | kanshi | xdg-desktop-portal-wlr | wob | wlogout | foot | kitty | glow | doom) echo "$config/$1" ;;
        herdr) echo "$config/herdr-app" ;;
        *) return 1 ;;
    esac
}

# Herdr writes settings.json itself, so merge the theme in rather than link it.
# ui_font is set only where the LCARS bar font is installed.
herdr_settings() {
    file="$config/herdr-app/settings.json"
    font=
    if command -v fc-list >/dev/null 2>&1 && fc-list | grep -q "Liberation Sans Narrow"; then
        font="Liberation Sans Narrow"
    fi
    if ! command -v python3 >/dev/null 2>&1; then
        echo "python3 not found: pick lcars in Herdr's settings" >&2
        return 0
    fi
    python3 -I - "$file" "$font" "$stamp" "$dry" <<'EOF'
import json, os, shutil, sys
path, font, stamp, dry = sys.argv[1:]
s = json.load(open(path)) if os.path.exists(path) else {}
want = {"theme": "lcars", **({"ui_font": font} if font else {})}
if all(s.get(k) == v for k, v in want.items()):
    sys.exit(0)
print("set " + ", ".join(f"{k}={v}" for k, v in want.items()) + " in " + path)
if dry == "true":
    sys.exit(0)
if os.path.exists(path):
    shutil.copy(path, f"{path}.bak-{stamp}")
os.makedirs(os.path.dirname(path), exist_ok=True)
s.update(want)
with open(path, "w") as f:
    json.dump(s, f, indent=2)
    f.write("\n")
EOF
    # Apply now if a Herdr window is open; harmless if not.
    if ! "$dry" && command -v herdr-app >/dev/null 2>&1; then
        herdr-app do app.theme --name lcars >/dev/null 2>&1 || true
    fi
}

dry=false
if [ "${1:-}" = "-n" ]; then
    dry=true
    shift
fi
[ $# -gt 0 ] || set -- $defaults

for target in "$@"; do
    if [ ! -d "$root/targets/$target" ] || ! dir=$(dest "$target"); then
        echo "unknown target: $target" >&2
        exit 1
    fi
    # README.md and .dir-locals.el are documentation and per-project files.
    find "$root/targets/$target" -type f ! -name README.md ! -name .dir-locals.el |
    while IFS= read -r src; do
        dst="$dir/${src#"$root/targets/$target/"}"
        if [ "$(readlink "$dst" 2>/dev/null || true)" = "$src" ]; then
            continue
        fi
        echo "link $dst -> $src"
        "$dry" && continue
        mkdir -p "$(dirname "$dst")"
        if [ -e "$dst" ] || [ -L "$dst" ]; then
            mv "$dst" "$dst.bak-$stamp"
        fi
        ln -s "$src" "$dst"
    done
    if [ "$target" = herdr ]; then
        herdr_settings
    fi
done
