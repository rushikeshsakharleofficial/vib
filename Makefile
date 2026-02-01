NAME := vib
VERSION := 1.0.0
RELEASE := 1

NATIVE_ARCH := $(shell uname -m)
NATIVE_GOARCH := $(shell go env GOARCH)

ARCHS := amd64 arm64

BINARY := $(NAME)
BUILDDIR := build
RPMDIR := $(BUILDDIR)/rpm
DEBDIR := $(BUILDDIR)/deb

.PHONY: all build build-all clean rpm deb rpm-all deb-all install man packages-all

all: build

build:
	@echo "Building $(NAME) v$(VERSION) for $(NATIVE_GOARCH)..."
	CGO_ENABLED=0 GOOS=linux GOARCH=$(NATIVE_GOARCH) go build -ldflags="-s -w" -o $(BUILDDIR)/$(BINARY)-$(NATIVE_GOARCH) ./cmd/vib
	@ln -sf $(BINARY)-$(NATIVE_GOARCH) $(BUILDDIR)/$(BINARY)

build-all:
	@echo "Building $(NAME) v$(VERSION) for all architectures..."
	@mkdir -p $(BUILDDIR)
	@for arch in $(ARCHS); do \
		echo "  Building for $$arch..."; \
		CGO_ENABLED=0 GOOS=linux GOARCH=$$arch go build -ldflags="-s -w" -o $(BUILDDIR)/$(BINARY)-$$arch ./cmd/vib; \
	done
	@ln -sf $(BINARY)-$(NATIVE_GOARCH) $(BUILDDIR)/$(BINARY)
	@echo "Binaries built:"
	@ls -lh $(BUILDDIR)/$(BINARY)-*

man:
	@echo "Installing man page..."
	@mkdir -p /usr/share/man/man1
	@cp man/$(NAME).1 /usr/share/man/man1/
	@gzip -f /usr/share/man/man1/$(NAME).1
	@mandb -q 2>/dev/null || true

install: build man
	@echo "Installing $(NAME)..."
	@install -Dm755 $(BUILDDIR)/$(BINARY) /usr/local/bin/$(BINARY)
	@mkdir -p /etc/vib
	@install -Dm644 config/vib.conf /etc/vib/vib.conf
	@mkdir -p /usr/share/bash-completion/completions
	@install -Dm644 completions/vib.bash /usr/share/bash-completion/completions/$(BINARY)
	@mkdir -p /usr/share/zsh/vendor-completions
	@install -Dm644 completions/_vib /usr/share/zsh/vendor-completions/_$(BINARY)
	@echo "Installed to /usr/local/bin/$(BINARY)"

rpm:
ifndef GOARCH
	$(eval GOARCH := $(NATIVE_GOARCH))
endif
	$(eval RPM_ARCH := $(if $(filter amd64,$(GOARCH)),x86_64,$(if $(filter arm64,$(GOARCH)),aarch64,$(GOARCH))))
	@echo "Building RPM package for $(RPM_ARCH)..."
	@if [ ! -f $(BUILDDIR)/$(BINARY)-$(GOARCH) ]; then \
		CGO_ENABLED=0 GOOS=linux GOARCH=$(GOARCH) go build -ldflags="-s -w" -o $(BUILDDIR)/$(BINARY)-$(GOARCH) ./cmd/vib; \
	fi
	@mkdir -p $(RPMDIR)/$(RPM_ARCH)/BUILD $(RPMDIR)/$(RPM_ARCH)/RPMS $(RPMDIR)/$(RPM_ARCH)/SOURCES $(RPMDIR)/$(RPM_ARCH)/SPECS
	@cp $(BUILDDIR)/$(BINARY)-$(GOARCH) $(RPMDIR)/$(RPM_ARCH)/SOURCES/$(BINARY)
	@cp man/$(NAME).1 $(RPMDIR)/$(RPM_ARCH)/SOURCES/
	@gzip -f $(RPMDIR)/$(RPM_ARCH)/SOURCES/$(NAME).1 2>/dev/null || true
	@cp completions/vib.bash $(RPMDIR)/$(RPM_ARCH)/SOURCES/
	@cp completions/_vib $(RPMDIR)/$(RPM_ARCH)/SOURCES/
	@cp config/vib.conf $(RPMDIR)/$(RPM_ARCH)/SOURCES/
	@cp packaging/rpm/$(NAME).spec $(RPMDIR)/$(RPM_ARCH)/SPECS/
	@rpmbuild --define "_topdir $(PWD)/$(RPMDIR)/$(RPM_ARCH)" \
		--define "_version $(VERSION)" \
		--define "_release $(RELEASE)" \
		--define "_rpmfilename %%{NAME}-%%{VERSION}-%%{RELEASE}.$(RPM_ARCH).rpm" \
		--define "__arch_install_post %{nil}" \
		--define "_binaries_in_noarch_packages_terminate_build 0" \
		--target noarch-linux \
		-bb $(RPMDIR)/$(RPM_ARCH)/SPECS/$(NAME).spec
	@mkdir -p $(RPMDIR)/$(RPM_ARCH)/RPMS/$(RPM_ARCH)
	@mv $(RPMDIR)/$(RPM_ARCH)/RPMS/noarch/$(NAME)-$(VERSION)-$(RELEASE).$(RPM_ARCH).rpm $(RPMDIR)/$(RPM_ARCH)/RPMS/$(RPM_ARCH)/ 2>/dev/null || \
		mv $(RPMDIR)/$(RPM_ARCH)/RPMS/noarch/$(NAME)-$(VERSION)-$(RELEASE).noarch.rpm $(RPMDIR)/$(RPM_ARCH)/RPMS/$(RPM_ARCH)/$(NAME)-$(VERSION)-$(RELEASE).$(RPM_ARCH).rpm 2>/dev/null || true
	@echo "RPM package created: $(RPMDIR)/$(RPM_ARCH)/RPMS/$(RPM_ARCH)/$(NAME)-$(VERSION)-$(RELEASE).$(RPM_ARCH).rpm"

rpm-all: build-all
	@$(MAKE) rpm GOARCH=amd64
	@$(MAKE) rpm GOARCH=arm64

deb:
ifndef GOARCH
	$(eval GOARCH := $(NATIVE_GOARCH))
endif
	$(eval DEB_ARCH := $(GOARCH))
	@echo "Building DEB package for $(DEB_ARCH)..."
	@if [ ! -f $(BUILDDIR)/$(BINARY)-$(GOARCH) ]; then \
		CGO_ENABLED=0 GOOS=linux GOARCH=$(GOARCH) go build -ldflags="-s -w" -o $(BUILDDIR)/$(BINARY)-$(GOARCH) ./cmd/vib; \
	fi
	@mkdir -p $(DEBDIR)/$(NAME)_$(VERSION)-$(RELEASE)_$(DEB_ARCH)/DEBIAN
	@mkdir -p $(DEBDIR)/$(NAME)_$(VERSION)-$(RELEASE)_$(DEB_ARCH)/usr/bin
	@mkdir -p $(DEBDIR)/$(NAME)_$(VERSION)-$(RELEASE)_$(DEB_ARCH)/usr/share/man/man1
	@mkdir -p $(DEBDIR)/$(NAME)_$(VERSION)-$(RELEASE)_$(DEB_ARCH)/usr/share/bash-completion/completions
	@mkdir -p $(DEBDIR)/$(NAME)_$(VERSION)-$(RELEASE)_$(DEB_ARCH)/usr/share/zsh/vendor-completions
	@mkdir -p $(DEBDIR)/$(NAME)_$(VERSION)-$(RELEASE)_$(DEB_ARCH)/etc/vib
	@cp $(BUILDDIR)/$(BINARY)-$(GOARCH) $(DEBDIR)/$(NAME)_$(VERSION)-$(RELEASE)_$(DEB_ARCH)/usr/bin/$(BINARY)
	@cp man/$(NAME).1 $(DEBDIR)/$(NAME)_$(VERSION)-$(RELEASE)_$(DEB_ARCH)/usr/share/man/man1/
	@gzip -f $(DEBDIR)/$(NAME)_$(VERSION)-$(RELEASE)_$(DEB_ARCH)/usr/share/man/man1/$(NAME).1 2>/dev/null || true
	@cp completions/vib.bash $(DEBDIR)/$(NAME)_$(VERSION)-$(RELEASE)_$(DEB_ARCH)/usr/share/bash-completion/completions/$(BINARY)
	@cp completions/_vib $(DEBDIR)/$(NAME)_$(VERSION)-$(RELEASE)_$(DEB_ARCH)/usr/share/zsh/vendor-completions/_$(BINARY)
	@cp config/vib.conf $(DEBDIR)/$(NAME)_$(VERSION)-$(RELEASE)_$(DEB_ARCH)/etc/vib/
	@sed -e "s/{{VERSION}}/$(VERSION)/g" -e "s/{{ARCH}}/$(DEB_ARCH)/g" packaging/deb/control > $(DEBDIR)/$(NAME)_$(VERSION)-$(RELEASE)_$(DEB_ARCH)/DEBIAN/control
	@cp packaging/deb/postinst $(DEBDIR)/$(NAME)_$(VERSION)-$(RELEASE)_$(DEB_ARCH)/DEBIAN/
	@cp packaging/deb/conffiles $(DEBDIR)/$(NAME)_$(VERSION)-$(RELEASE)_$(DEB_ARCH)/DEBIAN/
	@chmod 755 $(DEBDIR)/$(NAME)_$(VERSION)-$(RELEASE)_$(DEB_ARCH)/DEBIAN/postinst
	@dpkg-deb --build $(DEBDIR)/$(NAME)_$(VERSION)-$(RELEASE)_$(DEB_ARCH)
	@echo "DEB package created: $(DEBDIR)/$(NAME)_$(VERSION)-$(RELEASE)_$(DEB_ARCH).deb"

deb-all: build-all
	@$(MAKE) deb GOARCH=amd64
	@$(MAKE) deb GOARCH=arm64

packages-all: build-all deb-all rpm-all
	@echo ""
	@echo "==============================================="
	@echo "All packages built successfully!"
	@echo "==============================================="
	@echo ""
	@echo "Binaries:"
	@ls -lh $(BUILDDIR)/$(BINARY)-* 2>/dev/null || true
	@echo ""
	@echo "DEB packages:"
	@ls -lh $(DEBDIR)/*.deb 2>/dev/null || true
	@echo ""
	@echo "RPM packages:"
	@find $(RPMDIR) -name "*.rpm" -exec ls -lh {} \; 2>/dev/null || true

clean:
	@rm -rf $(BUILDDIR)
	@echo "Cleaned build directory"
