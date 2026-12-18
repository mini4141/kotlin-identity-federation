FROM openidentityplatform/openidm:7.2.0
COPY --chown=openidm:root conf/ /opt/openidm/conf/
COPY --chown=openidm:root script/ /opt/openidm/script/
COPY --chown=openidm:root --chmod=755 docker-start.sh /opt/openidm/docker-start.sh
ENTRYPOINT ["/opt/openidm/docker-start.sh"]
