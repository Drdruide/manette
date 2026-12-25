# The site of Manette, built from the repository and served by nginx on port 80.
#
#   docker build -f site/Dockerfile -t manette-site .     from the root of the repository
FROM ubuntu:24.04 AS build
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates clang curl git lld && rm -rf /var/lib/apt/lists/*

# The compiler, at the version the app is built with. Its archive is checked before it is opened.
ARG BLOOD=0.0.23
RUN case "$(uname -m)" in \
      x86_64) ARCH=x86_64 SUM=22bc7b4896607dfc0d69dab91db54416b94367b81646e77d12054f682866ec9a ;; \
      aarch64) ARCH=arm64 SUM=d91624e00ac7560d213b17b6e0e44bd147710971a15a4fbd6985bf6efb506d7e ;; \
    esac \
 && curl -fsSL -o /tmp/blood.tar.gz "https://github.com/anomalyco/blood/releases/download/v$BLOOD/blood-$BLOOD-linux-$ARCH.tar.gz" \
 && echo "$SUM  /tmp/blood.tar.gz" | sha256sum -c - \
 && mkdir -p /opt/blood && tar -xzf /tmp/blood.tar.gz -C /opt/blood && rm /tmp/blood.tar.gz
ENV PATH="/opt/blood:$PATH"

WORKDIR /manette
# The packages first: they change less often than the pages.
COPY package.lock workspace.blood ./
COPY blood/package.blood blood/
COPY site/demo/package.blood site/demo/
COPY site/pages/package.blood site/pages/
RUN blood pkg fetch
COPY . .
# Compressed once here rather than at each visit, and readable by nginx, which is another user.
RUN scripts/build-site.sh \
 && chmod -R a+rX site/public \
 && find site/public -type f \( -name '*.html' -o -name '*.css' -o -name '*.js' -o -name '*.svg' -o -name '*.wasm' -o -name '*.txt' -o -name '*.xml' \) -exec gzip -9k {} +

FROM nginx:1.29-alpine
RUN rm -r /usr/share/nginx/html
COPY site/nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /manette/site/public /usr/share/nginx/html
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s CMD wget -q -O /dev/null http://127.0.0.1/ || exit 1
