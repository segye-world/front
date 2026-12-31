# segye_world

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## 릴리즈 빌드 (Android)

### 1. 업로드 키 만들기 (처음 한 번)

저장소 밖의 폴더에 키스토어를 만듭니다. 비밀번호는 명령을 실행하면 물어봅니다.

```powershell
mkdir "$HOME\keys"
keytool -genkeypair -v -keystore "$HOME\keys\onharu-upload.jks" -storetype PKCS12 -alias upload -keyalg RSA -keysize 2048 -validity 10000
```

`android/key.properties.example`을 `android/key.properties`로 복사하고 키스토어 경로와 비밀번호를 채웁니다. PKCS12 키스토어는 `storePassword`와 `keyPassword`가 같습니다.

키스토어와 비밀번호는 팀 비밀 저장소에 백업합니다. 저장소·이슈·채팅에는 올리지 않습니다.

### 2. 앱 번들 만들기

`pubspec.yaml`의 `version: x.y.z+N`에서 `N`을 올린 뒤 Git Bash에서 실행합니다. 서버 주소는 `https://`여야 합니다.

```bash
API_BASE_URL=https://<서버 주소> KAKAO_NATIVE_APP_KEY=<네이티브 앱 키> tool/build_release.sh
```

결과물은 `build/app/outputs/bundle/release/app-release.aab`입니다.

### 3. 업로드 전 확인

- 업로드 키와 Play 앱 서명 키의 키 해시를 Kakao Developers에 등록했는지 확인합니다. 빠지면 카카오 로그인이 실패합니다.
- 릴리즈 빌드를 실기기에 설치해 로그인, 일정·수입·지출 조회와 저장, 알림을 확인합니다.
