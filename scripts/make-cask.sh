#!/usr/bin/env bash
# Usage: scripts/make-cask.sh --version X.Y.Z --sha256 <checksum>
set -euo pipefail
export LC_ALL=C

version=
sha256=
while [[ $# -gt 0 ]]; do
    case "$1" in
        --version) version="${2:-}" ;;
        --sha256) sha256="${2:-}" ;;
        *) echo "error: unknown argument '$1'" >&2; exit 1 ;;
    esac
    if [[ $# -lt 2 ]]; then
        echo "error: $1 needs a value" >&2
        exit 1
    fi
    shift 2
done

if ! [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "error: version must look like X.Y.Z" >&2
    exit 1
fi
if ! [[ "$sha256" =~ ^[0-9a-f]{64}$ ]]; then
    echo "error: sha256 must have 64 lowercase hexadecimal digits" >&2
    exit 1
fi

cat <<CASK
cask "revlimiter" do
  version "$version"
  sha256 "$sha256"

  url "https://github.com/stanleyoho/revlimiter/releases/download/v#{version}/Revlimiter-#{version}.dmg"
  name "Revlimiter"
  desc "Menu bar usage tracker for AI coding assistants"
  homepage "https://github.com/stanleyoho/revlimiter"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: ">= :sonoma"

  app "Revlimiter.app"

  uninstall quit: "io.github.stanleyoho.revlimiter"

  zap trash: [
    "~/Library/Application Support/Revlimiter",
    "~/Library/Preferences/io.github.stanleyoho.revlimiter.plist",
  ]

  caveats <<~EOS
    Revlimiter is not notarized. Follow the first launch instructions:
      https://github.com/stanleyoho/revlimiter#first-launch
  EOS
end
CASK
