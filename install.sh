#!/bin/sh
# odok installer — one command, two answers:
#
#   curl -fsSL https://raw.githubusercontent.com/helloodokai/odok/main/install.sh | sh
#
# Builds the CLI, installs it to ~/.local/bin, asks for your gateway key
# and your gateway app's path, and saves them to ~/.config/odok/env
# (readable only by you, loaded in new terminals).
#
# No questions asked if both are already set:
#
#   curl -fsSL https://raw.githubusercontent.com/helloodokai/odok/main/install.sh \
#     | ODOKAI_KEY=... ODOKAI_APP=... sh
#
# Needs: git, a C compiler (gcc or clang), make.
set -e

say() { printf '\n%s\n' "$*"; }

# --- 1. the source -----------------------------------------------------------
if [ ! -f main.vow ]; then
	say "==> getting the odok source"
	command -v git >/dev/null 2>&1 || { say "odok needs git to fetch its source"; exit 1; }
	SRC="${TMPDIR:-/tmp}/odok-src"
	rm -rf "$SRC"
	git clone --depth 1 https://github.com/helloodokai/odok.git "$SRC"
	cd "$SRC"
fi

# --- 2. the compiler ----------------------------------------------------------
# odok is written in current Vow. A stale vowc fails to parse it, so the
# source itself is the probe: if check fails on a fresh clone, the
# installed compiler is too old — refresh Vow from latest, then build.
if ! command -v vowc >/dev/null 2>&1; then
	say "==> installing the Vow compiler first"
	REFRESH_VOW=1
elif ! vowc check main.vow >/dev/null 2>&1; then
	say "==> your Vow compiler is older than odok's source — refreshing it"
	REFRESH_VOW=1
else
	REFRESH_VOW=0
fi
if [ "$REFRESH_VOW" = 1 ]; then
	V="${TMPDIR:-/tmp}/vow"
	rm -rf "$V"
	git clone --depth 1 https://github.com/helloodokai/vow.git "$V"
	sh "$V/install.sh"
	# the refreshed compiler must win, even if an older vowc is on PATH
	export PATH="$HOME/.local/bin:$PATH"
	command -v vowc >/dev/null 2>&1 || { say "vowc installed but not on PATH — open a new terminal and run this again"; exit 1; }
	if ! vowc check main.vow >/dev/null 2>&1; then
		say "odok needs a Vow compiler that can parse its source."
		say "A fresh one is at $HOME/.local/bin/vowc — make sure it comes first on your PATH."
		exit 1
	fi
fi

# --- 3. build and install -----------------------------------------------------
say "==> building odok"
vowc build main.vow -o odok --release
BIN="$HOME/.local/bin"
mkdir -p "$BIN"
cp odok "$BIN/odok"
say "==> installed $BIN/odok"

# --- 4. ask for the key and the app -------------------------------------------
# Under `curl | sh` the script's stdin is the script itself, so the
# questions read from the terminal (/dev/tty) instead of stdin.
HAVE_TTY=0
if ( exec 3<>/dev/tty ) 2>/dev/null; then
	exec 3<>/dev/tty 2>/dev/null
	HAVE_TTY=1
	trap 'stty echo < /dev/tty 2>/dev/null || true' EXIT
fi

if [ -z "${ODOKAI_KEY:-}" ]; then
	if [ "$HAVE_TTY" = 1 ]; then
		say "The CLI talks to a small gateway app in your Odokai."
		say "Not set one up yet? Stop here, do the README's gateway section, then run this again."
		printf 'Gateway key (hidden as you type): ' >&3
		stty -echo < /dev/tty 2>/dev/null || true
		read ODOKAI_KEY <&3 || true
		stty echo < /dev/tty 2>/dev/null || true
		printf '\n' >&3
	else
		say "==> no terminal to ask in and ODOKAI_KEY is not set — nothing saved."
		say "    Add these to ~/.config/odok/env , then run:  odok status"
		say "      export ODOKAI_KEY=your-gateway-key"
		say "      export ODOKAI_APP=/apps/you/odok-gateway"
		ODOKAI_KEY=""
	fi
fi

if [ -z "${ODOKAI_APP:-}" ] && [ -n "${ODOKAI_KEY:-}" ] && [ "$HAVE_TTY" = 1 ]; then
	printf 'Gateway app path (the public path of your published gateway app, e.g. /apps/you/odok-gateway): ' >&3
	read ODOKAI_APP <&3 || true
fi

# --- 5. save --------------------------------------------------------------------
CFG="$HOME/.config/odok"
if [ -n "${ODOKAI_KEY:-}" ] && [ -n "${ODOKAI_APP:-}" ]; then
	mkdir -p "$CFG"
	{
		echo '# odok CLI — written by install.sh'
		echo 'export PATH="$HOME/.local/bin:$PATH"'
		echo "export ODOKAI_KEY=\"$ODOKAI_KEY\""
		echo "export ODOKAI_APP=\"$ODOKAI_APP\""
	} > "$CFG/env"
	chmod 600 "$CFG/env"

	RC=""
	for f in .zshrc .bashrc .profile; do
		if [ -f "$HOME/$f" ]; then RC="$HOME/$f"; break; fi
	done
	if [ -z "$RC" ]; then
		if [ -x /bin/zsh ]; then RC="$HOME/.zshrc"; else RC="$HOME/.profile"; fi
		: > "$RC"
	fi
	if ! grep -q 'config/odok/env' "$RC" 2>/dev/null; then
		printf '\n# odok CLI\n[ -f "$HOME/.config/odok/env" ] && . "$HOME/.config/odok/env"\n' >> "$RC"
		say "==> $RC loads them in new terminals"
	fi
	say "==> key and app path saved to $CFG/env (only you can read it)"

	say "==> checking the gateway"
	. "$CFG/env"
	if "$BIN/odok" status; then
		say "odok is ready. Open a new terminal (or: source ~/.config/odok/env) and try:"
		say "  odok ask \"what is on my plate today?\""
	else
		say "odok is installed, but the gateway did not answer."
		say "If your gateway app isn't published yet, that's expected — publish it, then:  odok status"
	fi
else
	say "odok is installed to $BIN/odok — but key or app path is missing, so nothing was saved."
	say "Set both in $CFG/env (see the README), then:  odok status"
fi
