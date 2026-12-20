#!/bin/sh
# Installs Nagaya by YoruPixel for the current user. Nothing needs root.
#
#   curl -fsSL https://raw.githubusercontent.com/YoruPixel/nagaya-releases/main/install.sh | sh
#
# NAGAYA_VERSION       a release, like 0.1.0 (default: the latest)
# NAGAYA_LIB_DIR       where the programs go (default: ~/.local/lib/nagaya)
# NAGAYA_BIN_DIR       where the nagaya link goes (default: ~/.local/bin)
# NAGAYA_DOWNLOAD_URL  where to fetch from, for mirrors and testing
set -eu

programs="nagaya nagayad nagaya-helper nagaya-mon nagaya-shim"

fail() {
	printf 'nagaya install: %s\n' "$1" >&2
	exit 1
}

main() {
	[ "$(uname -s)" = Darwin ] || fail "only macOS is supported so far"
	case "$(uname -m)" in
	arm64) arch=arm64 ;;
	x86_64) arch=amd64 ;;
	*) fail "unsupported processor: $(uname -m)" ;;
	esac

	releases=https://github.com/YoruPixel/nagaya-releases/releases
	if [ -n "${NAGAYA_DOWNLOAD_URL:-}" ]; then
		base=$NAGAYA_DOWNLOAD_URL
	elif [ -n "${NAGAYA_VERSION:-}" ]; then
		base=$releases/download/v${NAGAYA_VERSION#v}
	else
		base=$releases/latest/download
	fi
	lib=${NAGAYA_LIB_DIR:-$HOME/.local/lib/nagaya}
	bin=${NAGAYA_BIN_DIR:-$HOME/.local/bin}
	archive=nagaya_darwin_$arch.tar.gz

	tmp=$(mktemp -d)
	trap 'rm -rf "$tmp"' EXIT
	for file in "$archive" checksums.txt; do
		curl -fsSL -o "$tmp/$file" "$base/$file" ||
			fail "could not download $base/$file; check the version and your connection"
	done

	# This catches a broken download. It is not a signature: the checksum comes
	# from the same place as the archive.
	want=$(awk -v name="$archive" '$2 == name { print $1 }' "$tmp/checksums.txt")
	[ -n "$want" ] || fail "checksums.txt does not list $archive"
	got=$(shasum -a 256 "$tmp/$archive" | awk '{ print $1 }')
	[ "$want" = "$got" ] || fail "$archive does not match its checksum; nothing was installed"

	mkdir "$tmp/out"
	# shellcheck disable=SC2046,SC2086 # one argument per program
	(cd "$tmp/out" && tar -xzf "$tmp/$archive" $(printf './%s ' $programs)) || fail "$archive is incomplete"

	mkdir -p "$lib" "$bin"
	if [ -e "$bin/nagaya" ] && [ ! -L "$bin/nagaya" ]; then
		fail "$bin/nagaya exists and is not a link; move it, then run this again"
	fi
	for program in $programs; do
		[ -f "$tmp/out/$program" ] && [ ! -L "$tmp/out/$program" ] || fail "$program in $archive is not a file"
		chmod 755 "$tmp/out/$program"
		mv -f "$tmp/out/$program" "$lib/$program"
	done
	ln -sf "$lib/nagaya" "$bin/nagaya"

	printf 'Installed %s in %s\n' "$("$lib/nagaya" --version)" "$lib"
	# shellcheck disable=SC2016 # $PATH is for the user's shell, not this one
	case ":$PATH:" in
	*":$bin:"*) ;;
	*) printf 'Add this to your shell profile:\n  export PATH="%s:$PATH"\n' "$bin" ;;
	esac
	cat <<EOF
Next:
  nagaya setup     .test names and HTTPS (optional; asks first)
  nagaya init      in your project's folder
Updating: nagaya self update, then: nagaya daemon stop
Removing: nagaya uninstall, then delete $lib and $bin/nagaya
EOF
}

# Last, so that a script cut off in transit does nothing.
main "$@"
