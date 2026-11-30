# ecom-ruby-base

Minimal Debian 11 (Bullseye) base Docker images with Ruby 3.3.14 compiled from official source and Bundler 4.0.3 pre-installed.

## Usage

```dockerfile
FROM ghcr.io/ayb/ecom-ruby-base:3.3.14-bullseye-builder AS builder
# ... bundle install ...

FROM ghcr.io/ayb/ecom-ruby-base:3.3.14-bullseye
# ... copy gems and application code ...
```

## Tags

- **Runtime (lean, no compilers):**
  - `ghcr.io/ayb/ecom-ruby-base:3.3.14-bullseye`
  - `ghcr.io/ayb/ecom-ruby-base:latest`
- **Builder (compilers & `-dev` headers for native gems):**
  - `ghcr.io/ayb/ecom-ruby-base:3.3.14-bullseye-builder`
  - `ghcr.io/ayb/ecom-ruby-base:builder-latest`
