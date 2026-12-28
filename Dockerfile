FROM ubuntu:24.04
ENV DEBIAN_FRONTEND=noninteractive

# EPrints 3.4.7 dependencies (official Debian/Ubuntu install guide)
RUN apt-get update && apt-get install -y --no-install-recommends \
    perl libncurses6 libselinux1 apache2 libapache2-mod-perl2 \
    libxml-libxml-perl libunicode-string-perl libterm-readkey-perl \
    libmime-lite-perl libmime-types-perl libdigest-sha-perl \
    libdbd-mysql-perl libxml-parser-perl libxml2-dev libxml-twig-perl \
    libarchive-any-perl libjson-perl liblwp-protocol-https-perl \
    libtext-unidecode-perl lynx wget ghostscript poppler-utils antiword \
    elinks texlive-base texlive-binaries psutils imagemagick adduser \
    tar gzip unzip libsearch-xapian-perl libtex-encode-perl \
    libio-string-perl python3-html2text make libexpat1-dev libxslt1-dev \
    libcgi-pm-perl libconfig-general-perl libfile-bom-perl libfile-slurp-perl \
    libhttp-message-perl libwww-perl liburi-perl libxml-dom-perl libxml-sax-perl \
    libxml-namespacesupport-perl libxml-sax-base-perl libyaml-tiny-perl \
    libxml-libxslt-perl libnet-smtp-ssl-perl \
    mariadb-client \
    && rm -rf /var/lib/apt/lists/*

# eprints user. Force uid 1000 to match the usual first host user, so
# bind-mounted files stay writable from both the host and the container.
RUN (userdel -r ubuntu 2>/dev/null || true) \
    && (groupdel ubuntu 2>/dev/null || true) \
    && useradd -u 1000 -m -s /bin/bash eprints \
    && usermod -a -G eprints www-data \
    && usermod -a -G www-data eprints

# Apache: mod_perl + prefork MPM (same choice as the 3.4.4 image: mod_perl is
# not thread safe and the event MPM caused segfaults with XML::LibXSLT).
RUN a2enmod perl \
    && (a2dismod mpm_event || true) \
    && a2enmod mpm_prefork \
    && echo "ServerName localhost" > /etc/apache2/conf-available/servername.conf \
    && a2enconf servername

RUN sed -i \
    -e 's/^export APACHE_RUN_USER=.*/export APACHE_RUN_USER=eprints/' \
    -e 's/^export APACHE_RUN_GROUP=.*/export APACHE_RUN_GROUP=eprints/' \
    /etc/apache2/envvars

# Install the EPrints 3.4.7 source tree at the path baked into
# perl_lib/EPrints/SystemSettings.pm
RUN mkdir -p /opt/eprints3
COPY --chown=eprints:eprints . /opt/eprints3/
WORKDIR /opt/eprints3

# A git checkout may not contain the generated SystemSettings.pm
RUN if [ ! -f perl_lib/EPrints/SystemSettings.pm ]; then \
    cp perl_lib/EPrints/SystemSettings.pm.tmpl perl_lib/EPrints/SystemSettings.pm; \
    fi \
    && chown -R eprints:eprints /opt/eprints3

COPY --chmod=755 entrypoint.sh /entrypoint.sh
EXPOSE 80 443
ENTRYPOINT ["/entrypoint.sh"]
CMD ["apache2ctl", "-D", "FOREGROUND"]
