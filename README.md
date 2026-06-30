# integration_keycloak

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Docker Build

Build APK dengan Docker:

```sh
docker build --target artifact -t integration-keycloak:artifact .
```

Build dengan metadata dari CI/CD:

```sh
docker build \
  --target artifact \
  --build-arg BUILD_TARGET=apk \
  --build-arg BUILD_MODE=release \
  --build-arg BUILD_NAME="${BUILD_NAME}" \
  --build-arg BUILD_NUMBER="${BUILD_NUMBER}" \
  -t "${IMAGE_NAME}:${IMAGE_TAG}" \
  .
```

Kalau perubahan source sudah benar tapi hasil build masih memakai layer lama,
jalankan build dengan cache bersih:

```sh
docker build --no-cache --target artifact -t integration-keycloak:artifact .
```
