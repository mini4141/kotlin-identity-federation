# Built from the repo root after ./gradlew :hub:bootJar
FROM eclipse-temurin:21.0.13.1_2-jre-alpine
ARG OTEL_AGENT_VERSION=2.34.0
ADD https://repo1.maven.org/maven2/io/opentelemetry/javaagent/opentelemetry-javaagent/${OTEL_AGENT_VERSION}/opentelemetry-javaagent-${OTEL_AGENT_VERSION}.jar /otel/opentelemetry-javaagent.jar
RUN apk upgrade --no-cache && addgroup -S app && adduser -S -G app app && chmod 444 /otel/opentelemetry-javaagent.jar
COPY hub/build/libs/hub.jar /app/app.jar
USER app
EXPOSE 9000
ENV JAVA_TOOL_OPTIONS="-javaagent:/otel/opentelemetry-javaagent.jar -XX:MaxRAMPercentage=75"
HEALTHCHECK --interval=10s --timeout=3s --retries=30 CMD wget -qO- http://127.0.0.1:9000/healthz || exit 1
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
