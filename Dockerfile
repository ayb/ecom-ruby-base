# syntax=docker/dockerfile:1
###############################################################################
# Stage 1: ruby-base — Debian 11 (Bullseye) + Ruby 3.3.14 + Bundler 4.0.3
###############################################################################
FROM ruby:3.3.5-slim-bullseye AS ruby-base

LABEL org.opencontainers.image.source="https://github.com/ayb/ecom-ruby-base"
LABEL org.opencontainers.image.description="Debian 11 (Bullseye) base image with Ruby 3.3.14 and Bundler 4.0.3"

ENV LANG=C.UTF-8
ENV RUBY_MAJOR=3.3
ENV RUBY_VERSION=3.3.14
ENV RUBY_DOWNLOAD_SHA256=e24ef6d97095a9c42bf8259a2de33a25aac8d92bb48fefdbdc81724b87784854
ENV BUNDLER_VERSION=4.0.3

# Point apt to Debian Archive repositories (Bullseye is archived)
RUN echo "deb http://archive.debian.org/debian bullseye main contrib non-free" > /etc/apt/sources.list && \
    echo "deb http://archive.debian.org/debian bullseye-updates main contrib non-free" >> /etc/apt/sources.list && \
    echo "deb [check-valid-until=no] http://archive.debian.org/debian-security bullseye-security main contrib non-free" >> /etc/apt/sources.list && \
    echo 'Acquire::Check-Valid-Until "false";' > /etc/apt/apt.conf.d/99no-check-valid-until

# Compile Ruby from official source with YJIT enabled and purge temporary build dependencies
RUN set -eux; \
    savedAptMark="$(apt-mark showmanual)"; \
    apt-get update -qq; \
    apt-get install -y --no-install-recommends \
      autoconf \
      bison \
      ca-certificates \
      curl \
      dpkg-dev \
      gcc \
      libbz2-dev \
      libffi-dev \
      libgdbm-compat-dev \
      libgdbm-dev \
      libglib2.0-dev \
      libgmp-dev \
      libncurses-dev \
      libreadline-dev \
      libssl-dev \
      libxml2-dev \
      libxslt-dev \
      libyaml-dev \
      make \
      wget \
      xz-utils \
      zlib1g-dev \
    ; \
    # Install minimal Rust toolchain temporarily for YJIT (Bullseye's apt rustc 1.48 is too old for Ruby 3.3 YJIT)
    export RUSTUP_HOME=/tmp/rustup CARGO_HOME=/tmp/cargo; \
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain 1.75.0 --no-modify-path; \
    export PATH="${CARGO_HOME}/bin:${PATH}"; \
    rustc --version; \
    wget -O ruby.tar.xz "https://cache.ruby-lang.org/pub/ruby/${RUBY_MAJOR}/ruby-${RUBY_VERSION}.tar.xz"; \
    echo "${RUBY_DOWNLOAD_SHA256} *ruby.tar.xz" | sha256sum --check --strict; \
    mkdir -p /usr/src/ruby; \
    tar -xJf ruby.tar.xz -C /usr/src/ruby --strip-components=1; \
    rm ruby.tar.xz; \
    cd /usr/src/ruby; \
    gnuArch="$(dpkg-architecture --query DEB_BUILD_GNU_TYPE)"; \
    ./configure \
      --build="$gnuArch" \
      --disable-install-doc \
      --enable-shared \
      --enable-yjit \
    ; \
    make -j "$(nproc)"; \
    make install; \
    cd /; \
    rm -rf /usr/src/ruby /tmp/rustup /tmp/cargo; \
    apt-mark auto '.*' > /dev/null; \
    [ -z "$savedAptMark" ] || apt-mark manual $savedAptMark > /dev/null; \
    find /usr/local -type f -executable -not \( -name '*tkinter*' \) -exec ldd '{}' ';' \
      | awk '/=>/ { so = $(NF-1); if (index(so, "/usr/local/") == 1) { next }; gsub("^/(usr/)?", "", so); printf "*%s\n", so }' \
      | sort -u \
      | xargs -r dpkg-query --search \
      | cut -d: -f1 \
      | sort -u \
      | xargs -r apt-mark manual \
    ; \
    apt-get purge -y --auto-remove -o APT::AutoRemove::RecommendsImportant=false; \
    rm -rf /var/lib/apt/lists/*; \
    [ "$(ruby -e 'puts RUBY_VERSION')" = "$RUBY_VERSION" ]; \
    [ "$(ruby --yjit -e 'puts RubyVM::YJIT.enabled?')" = "true" ]

RUN gem install bundler -v "${BUNDLER_VERSION}" --no-document

###############################################################################
# Stage 2: builder — includes compilers and -dev headers for native Ruby gems
###############################################################################
FROM ruby-base AS builder

RUN rm -f /etc/apt/apt.conf.d/docker-clean && \
    apt-get update -qq && \
    apt-get install -y --no-install-recommends \
      build-essential gcc g++ git make curl ca-certificates \
      libpq-dev libxml2-dev libxslt1-dev && \
    rm -rf /var/lib/apt/lists/*

###############################################################################
# Stage 3: runtime — lean production runtime (no compilers, no -dev headers)
###############################################################################
FROM ruby-base AS runtime

RUN rm -f /etc/apt/apt.conf.d/docker-clean && \
    apt-get update -qq && \
    apt-get install -y --no-install-recommends \
      bash curl ca-certificates file \
      libpq5 postgresql-client \
      imagemagick \
      libxrender1 libxext6 fontconfig \
      libxml2 libxslt1.1 libjemalloc2 && \
    rm -rf /var/lib/apt/lists/*

RUN gem install foreman --no-document

# Enable YJIT by default for all production Ruby processes (web, jobs, console)
ENV RUBY_YJIT_ENABLE=1
