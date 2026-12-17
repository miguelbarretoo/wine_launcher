#!/bin/bash
# newgame.sh
# Steam-style Wine launcher creator
if [ $# -lt 2 ]; then
    echo "Usage:"
    echo "./newgame.sh <game_folder> <icon.png>"
    exit 1
fi
GAME_DIR="$(realpath "$1")"
ICON="$(realpath "$2")"
SCRIPT_DIR="$(dirname "$(realpath "$0")")"
# ID based on the folder name
FOLDER_NAME=$(basename "$GAME_DIR")
GAME_ID=$(echo "$FOLDER_NAME" | tr ' ' '_' | tr -cd '[:alnum:]_')
echo ""
echo "=============================="
echo " New Wine game"
echo "=============================="
echo ""
read -p "Game name: " GAME_NAME
if [ -z "$GAME_NAME" ]; then
    echo "Invalid name!"
    exit 1
fi
echo ""
echo "Executables found:"
find "$GAME_DIR" -type f -iname "*.exe" -printf " - %P\n"
echo ""
read -p "Executable name (.exe): " GAME_EXE
if [ -z "$GAME_EXE" ]; then
    echo "Invalid executable!"
    exit 1
fi
if [[ "$GAME_EXE" = /* ]]; then
    GAME_EXE_PATH="$GAME_EXE"
else
    GAME_EXE_PATH="$GAME_DIR/$GAME_EXE"
fi
if [ ! -f "$GAME_EXE_PATH" ]; then
    echo "Executable not found: $GAME_EXE"
    exit 1
fi
GAME_EXE_PATH="$(realpath "$GAME_EXE_PATH")"
GAME_EXE_DIR="$(dirname "$GAME_EXE_PATH")"
PREFIX="$SCRIPT_DIR/.tools/prefix"
LAUNCHER="$GAME_DIR/run.sh"
DESKTOP="$HOME/.local/share/applications/$GAME_ID.desktop"
WINE64="$SCRIPT_DIR/.tools/wine/Wine-GE-latest/bin/wine64"
WINEBOOT="$SCRIPT_DIR/.tools/wine/Wine-GE-latest/bin/wineboot"
WINESERVER="$SCRIPT_DIR/.tools/wine/Wine-GE-latest/bin/wineserver"
PREFIX_TIMEOUT=120

prefix_is_valid() {
    [ -d "$PREFIX/drive_c/windows" ] &&
    [ -d "$PREFIX/dosdevices" ] &&
    [ -s "$PREFIX/system.reg" ] &&
    [ -s "$PREFIX/user.reg" ] &&
    [ -s "$PREFIX/drive_c/windows/system32/kernel32.dll" ] &&
    (
        [ -s "$PREFIX/drive_c/windows/syswow64/kernel32.dll" ] ||
        {
            # Wine can use the legacy syswow64 layout or the newer WoW64-in-system32 layout.
            [ -s "$PREFIX/drive_c/windows/system32/wow64.dll" ] &&
            [ -s "$PREFIX/drive_c/windows/system32/wow64cpu.dll" ] &&
            [ -s "$PREFIX/drive_c/windows/system32/wow64win.dll" ]
        }
    )
}

echo ""
echo "Creating:"
echo "Name: $GAME_NAME"
echo "ID: $GAME_ID"
echo "EXE: $GAME_EXE"
echo ""
# first run: create or repair an incomplete prefix
if ! prefix_is_valid; then
    echo "Prefix missing or incomplete, initializing at:"
    echo "$PREFIX"
    if [ -e "$PREFIX" ]; then
        PREFIX_BACKUP="$PREFIX.incomplete.$(date +%s)"
        if ! mv "$PREFIX" "$PREFIX_BACKUP"; then
            echo "Could not move the incomplete Wine prefix out of the way."
            exit 1
        fi
        echo "Incomplete prefix moved to: $PREFIX_BACKUP"
    fi
    mkdir -p "$PREFIX"
    WINEBOOT_STATUS=0
    # shortcut: wineboot can wait forever after writing a usable prefix; the smoke test decides whether to continue.
    WINELOADER="$WINE64" WINEPREFIX="$PREFIX" timeout --foreground "$PREFIX_TIMEOUT" "$WINEBOOT" --init || WINEBOOT_STATUS=$?
    if [ "$WINEBOOT_STATUS" -ne 0 ]; then
        WINEPREFIX="$PREFIX" "$WINESERVER" -k >/dev/null 2>&1 || true
    fi
    if ! prefix_is_valid; then
        echo "Failed to initialize the Wine prefix (status $WINEBOOT_STATUS)."
        exit 1
    fi
    if ! WINEDEBUG=-all WINEPREFIX="$PREFIX" timeout --foreground 15 "$WINE64" cmd /c exit >/dev/null 2>&1; then
        echo "Wine prefix files exist, but Wine could not run cmd.exe."
        exit 1
    fi
    if [ "$WINEBOOT_STATUS" -ne 0 ]; then
        echo "wineboot did not exit cleanly, but the prefix passed the runtime check."
    fi
    echo "Prefix created."
    echo ""
fi
# install the complete bundled DXVK directory beside the selected executable
DXVK_DIR="$SCRIPT_DIR/dxvk"
if [ ! -d "$DXVK_DIR" ]; then
    echo "DXVK directory not found: $DXVK_DIR"
    exit 1
fi
echo "Copying DXVK DLLs to: $GAME_EXE_DIR"
if ! cp -av "$DXVK_DIR/." "$GAME_EXE_DIR/"; then
    echo "Failed to copy DXVK files."
    exit 1
fi
# create launcher
cat > "$LAUNCHER" <<EOF
#!/bin/bash
GAME_DIR="$GAME_DIR"
cd "\$GAME_DIR" || exit 1
gamemoderun env \\
WINEDLLOVERRIDES="d3d11,dxgi=n" \\
WINEPREFIX="$PREFIX" \\
"$WINE64" "$GAME_EXE"
EOF
chmod +x "$LAUNCHER"
# create shortcut
cat > "$DESKTOP" <<EOF
[Desktop Entry]
Name=$GAME_NAME
Comment=$GAME_NAME Launcher
Exec=$LAUNCHER
Icon=$ICON
Terminal=false
Type=Application
Categories=Game;
StartupNotify=true
EOF
chmod +x "$DESKTOP"
update-desktop-database ~/.local/share/applications 2>/dev/null
echo ""
echo "================================"
echo " Game created successfully!"
echo "================================"
echo ""
echo "🎮 $GAME_NAME"
echo "🚀 Launcher: $LAUNCHER"
