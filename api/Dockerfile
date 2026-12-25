FROM eclipse-temurin:21-jdk AS build
WORKDIR /src
COPY gradlew settings.gradle.kts build.gradle.kts gradle.properties ./
COPY gradle gradle
COPY src/main src/main
RUN bash ./gradlew --no-daemon installDist

FROM eclipse-temurin:21-jre
RUN useradd --system playlist
COPY --from=build /src/build/install/playlist-api /app
USER playlist
EXPOSE 8080
CMD ["/app/bin/playlist-api"]
