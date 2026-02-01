Name:           vib
Version:        %{_version}
Release:        %{_release}%{?dist}
Summary:        Backup files before editing with vim/nano

License:        MIT
URL:            https://github.com/rushikeshsakharleofficial/global-sys-utils

AutoReqProv:    no

Recommends:     vim
Suggests:       nano

%description
vib (Vim Backup) automatically creates timestamped backups of files
before opening them in an editor. Written in Go with zero external
dependencies. Preserves file permissions and ownership.

%install
mkdir -p %{buildroot}/usr/bin
mkdir -p %{buildroot}/usr/share/man/man1
mkdir -p %{buildroot}/usr/share/bash-completion/completions
mkdir -p %{buildroot}/usr/share/zsh/vendor-completions
mkdir -p %{buildroot}/etc/vib
install -m 755 %{_sourcedir}/vib %{buildroot}/usr/bin/
install -m 644 %{_sourcedir}/vib.1.gz %{buildroot}/usr/share/man/man1/
install -m 644 %{_sourcedir}/vib.bash %{buildroot}/usr/share/bash-completion/completions/%{name}
install -m 644 %{_sourcedir}/_vib %{buildroot}/usr/share/zsh/vendor-completions/_%{name}
install -m 644 %{_sourcedir}/vib.conf %{buildroot}/etc/vib/

%files
%attr(755, root, root) /usr/bin/%{name}
%attr(644, root, root) /usr/share/man/man1/%{name}.1.gz
%attr(644, root, root) /usr/share/bash-completion/completions/%{name}
%attr(644, root, root) /usr/share/zsh/vendor-completions/_%{name}
%config(noreplace) %attr(644, root, root) /etc/vib/vib.conf
%dir /etc/vib

%post
/usr/bin/mandb -q 2>/dev/null || true

%changelog
* Sat Feb 01 2026 Rushikesh Sakharle <rushikesh.sakharle@linuxhardened.com> - 1.0.0-1
- Initial release
- Automatic file backup before editing
- Configurable backup directory via env/config
- Support for vim, nano, vi editors
