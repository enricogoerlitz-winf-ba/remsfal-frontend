####
# This Dockerfile is used in order to build a container that runs the remsfal application in production mode
#
# Before building the container image run:
#
# npm run build
#
# Then, build the image with:
#
# docker build -f docker/Dockerfile -t remsfal/frontend:dev .
#
# Then run the container using:
#
# docker run -i --rm -p 8080:80 remsfal/frontend:dev
#
####
FROM nginx:stable

# use only label confrorm to OCI specifications https://github.com/opencontainers/image-spec/blob/main/annotations.md
LABEL org.opencontainers.image.authors="REMSFAL maintainers <info@remsfal.de>" \
      org.opencontainers.image.vendor="REMSFAL Immobiliensoftware GmbH <info@remsfal.online>" \
      org.opencontainers.image.title="REMSFAL Frontend" \
      org.opencontainers.image.url="https://github.com/remsfal/remsfal-frontend"

RUN apt-get update && apt-get upgrade -y \
    && apt-get --no-install-recommends install -y \
    htop  \
    vim  \
    && rm -rf /var/lib/apt/lists/*

# copy nginx base config as root
COPY docker/nginx/nginx.conf /etc/nginx/nginx.conf

# Remove default nginx config and make conf.d writable for nginx user
RUN rm -f /etc/nginx/conf.d/default.conf && \
    chmod 777 /etc/nginx/conf.d

# copy nginx template (will be processed by nginx with envsubst on startup)
COPY docker/nginx/templates /etc/nginx/templates

USER nginx
COPY dist /usr/share/nginx/html
