#!/bin/sh
# odok installer — builds the CLI.
# Needs: git, a C compiler (gcc or clang), make.
set -e

if ! command -v vowc >/dev/null 2>&1; then
	echo "vowc not found — installing Vow first"
	V=${TMPDIR:-/tmp}/vow
	rm -rf "$V"
	git clone --depth 1 https://github.com/helloodokai/vow.git "$V"
	sh "$V/install.sh"
	export PATH="$HOME/.local/bin:$PATH"
fi

vowc build main.vow -o odok --release

echo
echo "built: ./odok"
echo
echo "next:"
echo "  export ODOKAI_APP=\"/apps/<you>/odok-gateway\"   # your published gateway app's path"
echo "  export ODOKAI_KEY=\"<the key you answered in the app's environment>\""
echo "  ./odok status"
