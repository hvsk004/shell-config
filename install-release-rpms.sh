#!/bin/bash
# Called by shell-config.sh for tools missing from the enabled DNF repositories.
set -eu

arch=$(uname -m)
case "$arch" in
  x86_64|aarch64) ;;
  *) echo "No upstream RPM fallback for $* on $arch." >&2; exit 1 ;;
esac

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"

for pkg in "$@"; do
  case "$pkg" in
    bat)
      version=0.26.1
      repo=sharkdp/bat
      archive="bat-v$version-$arch-unknown-linux-musl.tar.gz"
      license="MIT OR Apache-2.0"
      if [[ "$arch" == x86_64 ]]; then
        sha256=0dcd8ac79732c0d5b136f11f4ee00e581440e16a44eab5b3105b611bbf2cf191
      else
        sha256=6369242c584065f195fb20cb36fbd7cb63ae690605bbe89868a7596b596c2c23
      fi
      ;;
    btop)
      version=1.4.8
      repo=aristocratos/btop
      archive="btop-$arch-unknown-linux-musl.tar.gz"
      license=Apache-2.0
      if [[ "$arch" == x86_64 ]]; then
        sha256=af589cf82cc9ea9c29ce050b9239a13bef2d1492256d476156e1054a42ce89ad
      else
        sha256=95328e26ab08f42033af26628e2d169206a5a420f35669ce17459ef85114c14c
      fi
      ;;
    *) echo "Unsupported release package: $pkg" >&2; exit 1 ;;
  esac

  url="https://github.com/$repo/releases/download/v$version/$archive"
  echo "Packaging $pkg $version from $url"
  curl -fLsS --retry 3 -o "$archive" "$url"
  printf '%s  %s\n' "$sha256" "$archive" | sha256sum -c -
  tar -xzf "$archive"

  cat > "$pkg.spec" <<EOF
Name: $pkg
Version: $version
Release: 1.local
Summary: $pkg upstream binary release
License: $license
URL: https://github.com/$repo

%description
Upstream release of $pkg packaged locally for DNF.

%install
cd "%{_topdir}"
%if "%{name}" == "bat"
cd "bat-v%{version}-%{_arch}-unknown-linux-musl"
install -Dm755 bat "%{buildroot}%{_bindir}/bat"
install -Dm644 bat.1 "%{buildroot}%{_mandir}/man1/bat.1"
%else
cd btop
install -Dm755 bin/btop "%{buildroot}%{_bindir}/btop"
mkdir -p "%{buildroot}%{_datadir}/btop"
cp -R themes "%{buildroot}%{_datadir}/btop/"
%endif
install -d "%{buildroot}%{_licensedir}/%{name}"
install -m644 LICENSE* "%{buildroot}%{_licensedir}/%{name}/"

%files
%{_bindir}/%{name}
%license %{_licensedir}/%{name}
%if "%{name}" == "bat"
%{_mandir}/man1/bat.1*
%else
%{_datadir}/btop
%endif
EOF
  rpmbuild -bb --define "_topdir $work" --define 'debug_package %{nil}' "$pkg.spec"
done

sudo dnf install -y "$work"/RPMS/"$arch"/*.rpm
