#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
MODE=auto
TARGET=""
SOURCE=""

usage() {
    cat <<'EOF'
Usage: InstallFullSaveSlots.sh [--native | --proton] [--target ZOMBOID_DIR] [ZIP_OR_MOD_DIR]

Checks FullSaveSlots in the selected Project Zomboid profile. If it is missing or
incomplete, installs it into ZOMBOID_DIR/mods/FullSaveSlots. With no source argument,
looks for FullSaveSlots.zip beside this script, in the current directory, or in
~/Downloads. --target names the Zomboid user-data directory containing mods/ and Saves/.
EOF
}

fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

while (($#)); do
    case "$1" in
        --native) MODE=native ;;
        --proton) MODE=proton ;;
        --target)
            (($# >= 2)) || fail '--target needs a Zomboid user-data directory.'
            TARGET=$2
            shift
            ;;
        -h|--help) usage; exit 0 ;;
        --*) fail "Unknown option: $1" ;;
        *) [[ -z "$SOURCE" ]] || fail 'Only one ZIP or mod-folder source can be given.'; SOURCE=$1 ;;
    esac
    shift
done

command -v realpath >/dev/null 2>&1 || fail 'realpath is required (available on SteamOS).'

if [[ -z "$SOURCE" ]]; then
    for candidate in "$SCRIPT_DIR/FullSaveSlots.zip" "$PWD/FullSaveSlots.zip" "$HOME/Downloads/FullSaveSlots.zip"; do
        if [[ -f "$candidate" ]]; then SOURCE=$candidate; break; fi
    done
fi

proton_roots=()
for steam in \
    "$HOME/.local/share/Steam" \
    "$HOME/.steam/steam" \
    "$HOME/.steam/root" \
    "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam"; do
    root="$steam/steamapps/compatdata/108600/pfx/drive_c/users/steamuser/Zomboid"
    [[ -d "$root" ]] && proton_roots+=("$root")
done

if [[ -n "$TARGET" ]]; then
    ZOMBOID_DIR="$(realpath -m -- "$TARGET")"
elif [[ "$MODE" == native ]]; then
    ZOMBOID_DIR="$HOME/Zomboid"
elif [[ "$MODE" == proton ]]; then
    ((${#proton_roots[@]})) || fail 'No existing Project Zomboid Proton profile found. Use --target with its Zomboid folder.'
    ZOMBOID_DIR="${proton_roots[0]}"
else
    ZOMBOID_DIR=""
    native_root="$HOME/Zomboid"
    # Reuse the profile where this mod already exists, so the script checks the intended copy.
    for root in "$native_root" "${proton_roots[@]}"; do
        if [[ -e "$root/mods/FullSaveSlots" ]]; then ZOMBOID_DIR="$root"; break; fi
    done
    # Otherwise prefer the profile with save data, which identifies the profile used by the game.
    if [[ -z "$ZOMBOID_DIR" ]]; then
        save_roots=()
        for root in "$native_root" "${proton_roots[@]}"; do
            [[ -d "$root/Saves" ]] && save_roots+=("$root")
        done
        if ((${#save_roots[@]} == 1)); then
            ZOMBOID_DIR="${save_roots[0]}"
        elif ((${#save_roots[@]} > 1)); then
            ZOMBOID_DIR="${save_roots[0]}"
            newest=0
            for root in "${save_roots[@]}"; do
                stamp="$(stat -c %Y "$root/Saves" 2>/dev/null || printf 0)"
                if ((stamp > newest)); then newest=$stamp; ZOMBOID_DIR="$root"; fi
            done
        elif [[ -d "$native_root" ]]; then
            ZOMBOID_DIR="$native_root"
        elif ((${#proton_roots[@]})); then
            ZOMBOID_DIR="${proton_roots[0]}"
        else
            ZOMBOID_DIR="$native_root"
        fi
    fi
fi

MODS="$ZOMBOID_DIR/mods"
DEST="$MODS/FullSaveSlots"

verify_install() {
    local dir=$1 info="$1/42/mod.info"
    [[ -f "$info" && -f "$dir/42/media/lua/client/FullSaveSlots.lua" && \
       -s "$dir/42/media/java/client/FullSaveSlotsJava.jar" && \
       -s "$dir/42/media/ui/HellfireMadeIt.png" ]] || return 1
    grep -Fqx 'id=FullSaveSlots' "$info" && \
    grep -Eq '^require=\\ZombieBuddy$' "$info" && \
    grep -Fqx 'javaJarFile=media/java/client/FullSaveSlotsJava.jar' "$info" || return 1
    if command -v unzip >/dev/null 2>&1; then
        unzip -tq "$dir/42/media/java/client/FullSaveSlotsJava.jar" >/dev/null 2>&1 || return 1
    fi
}

if verify_install "$DEST"; then
    printf 'FullSaveSlots is installed and its required files are present:\n  %s\n' "$DEST"
    printf 'Verified: mod ID, Lua code, bundled Java module, splash image, and ZombieBuddy dependency metadata.\n'
    printf 'Ensure ZombieBuddy is enabled and its Java agent is active when you launch the game.\n'
    exit 0
fi

[[ -n "$SOURCE" ]] || fail 'FullSaveSlots is missing or incomplete, and no ZIP was found. Put FullSaveSlots.zip beside this script, in ~/Downloads, or pass its path.'
[[ -e "$SOURCE" ]] || fail "Source not found: $SOURCE"
SOURCE="$(realpath -- "$SOURCE")"

WORK="$(mktemp -d)"
STAGE=""
BACKUP=""
cleanup() {
    local status=$?
    trap - EXIT
    if [[ -n "$STAGE" && -e "$STAGE" ]]; then rm -rf -- "$STAGE"; fi
    if ((status != 0)) && [[ -n "$BACKUP" && -e "$BACKUP" && -n "$DEST" ]]; then
        [[ ! -e "$DEST" ]] || rm -rf -- "$DEST"
        mv -- "$BACKUP" "$DEST" || true
    fi
    rm -rf -- "$WORK"
    exit "$status"
}
trap cleanup EXIT

if [[ -d "$SOURCE" ]]; then
    if [[ -f "$SOURCE/42/mod.info" ]]; then
        PACKAGE="$SOURCE"
    elif [[ -f "$SOURCE/FullSaveSlots/42/mod.info" ]]; then
        PACKAGE="$SOURCE/FullSaveSlots"
    else
        fail 'Folder does not contain FullSaveSlots/42/mod.info or 42/mod.info.'
    fi
else
    command -v unzip >/dev/null 2>&1 || fail 'unzip is required to read the mod ZIP.'
    [[ "${SOURCE,,}" == *.zip ]] || fail 'Source must be a .zip file or an extracted mod folder.'
    unzip -tq "$SOURCE" >/dev/null || fail 'ZIP integrity check failed.'
    while IFS= read -r entry; do
        case "$entry" in
            /*|../*|*/../*|*/..|..|[A-Za-z]:/*) fail "Unsafe path in ZIP: $entry" ;;
        esac
    done < <(unzip -Z1 "$SOURCE")
    unzip -q "$SOURCE" -d "$WORK/unpacked"
    if [[ -f "$WORK/unpacked/FullSaveSlots/42/mod.info" ]]; then
        PACKAGE="$WORK/unpacked/FullSaveSlots"
    elif [[ -f "$WORK/unpacked/42/mod.info" ]]; then
        PACKAGE="$WORK/unpacked"
    else
        fail 'ZIP does not contain FullSaveSlots/42/mod.info (or 42/mod.info).'
    fi
fi

verify_install "$PACKAGE" || fail 'Package is incomplete or its mod.info metadata is incorrect.'
if [[ -f "$PACKAGE/42/media/java/client/FullSaveSlotsJava.jar" ]] && command -v unzip >/dev/null 2>&1; then
    unzip -tq "$PACKAGE/42/media/java/client/FullSaveSlotsJava.jar" >/dev/null || fail 'The bundled Java module is damaged.'
fi

if command -v pgrep >/dev/null 2>&1 && pgrep -f '[z]ombie.gameStates.MainScreenState|[P]rojectZomboid64' >/dev/null; then
    fail 'Close Project Zomboid before installing or replacing the mod.'
fi

mkdir -p -- "$MODS"
STAGE="$MODS/.FullSaveSlots-install.$$"
rm -rf -- "$STAGE"
cp -a -- "$PACKAGE" "$STAGE"
verify_install "$STAGE" || fail 'Staged copy did not pass the installation checks.'

if [[ -e "$DEST" ]]; then
    mkdir -p -- "$ZOMBOID_DIR/mods-backup"
    BACKUP="$ZOMBOID_DIR/mods-backup/FullSaveSlots-$(date +%Y%m%d-%H%M%S)-$$"
    mv -- "$DEST" "$BACKUP"
fi
mv -- "$STAGE" "$DEST"
STAGE=""
verify_install "$DEST" || fail 'Installed files did not pass the final verification.'

printf 'Installed and verified FullSaveSlots at:\n  %s\n' "$DEST"
[[ -z "$BACKUP" ]] || printf 'Previous copy backed up at:\n  %s\n' "$BACKUP"
printf 'Verified: mod ID, Lua code, bundled Java module, splash image, and ZombieBuddy dependency metadata.\n'
printf 'Ensure ZombieBuddy is enabled and its Java agent is active when you launch the game.\n'
