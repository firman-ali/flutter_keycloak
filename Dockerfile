# syntax=docker/dockerfile:1.7

ARG FLUTTER_IMAGE=ghcr.io/cirruslabs/flutter:stable
FROM ${FLUTTER_IMAGE} AS deps

WORKDIR /app

COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get

FROM deps AS build

COPY . .

ARG BUILD_TARGET=apk
ARG BUILD_MODE=release
ARG BUILD_NAME=
ARG BUILD_NUMBER=

RUN set -eux; \
    flutter config --no-analytics; \
    build_cmd="flutter build ${BUILD_TARGET} --${BUILD_MODE}"; \
    if [ -n "${BUILD_NAME}" ]; then build_cmd="${build_cmd} --build-name ${BUILD_NAME}"; fi; \
    if [ -n "${BUILD_NUMBER}" ]; then build_cmd="${build_cmd} --build-number ${BUILD_NUMBER}"; fi; \
    sh -c "${build_cmd}"

FROM scratch AS artifact

COPY --from=build /app/build /build
