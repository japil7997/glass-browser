# Glass Browser
Tauri v2 기반 초경량 브라우저 (OS 내장 웹뷰 사용 → 설치 파일 수 MB).
기능: 비밀번호 저장/자동입력(AES-256-GCM, 키는 OS 키체인), 방문기록, 북마크, 글래스모피즘 UI.

## 준비
Rust(rustup), Node.js. Windows는 WebView2(기본 내장), Linux는 webkit2gtk-4.1 필요.

## 실행
    npm install
    npm run icon     # app-icon.png(1024x1024) 준비 후 1회
    npm run dev
    npm run build    # src-tauri/target/release/bundle/

## 구조
- src/index.html : UI 전체(툴바 + 사이드패널), 바닐라 JS
- src-tauri/src/main.rs : 창/웹뷰 레이아웃, 데이터 저장, 명령(commands)
- src-tauri/src/inject.js : 웹페이지에 주입되는 비밀번호 감지/자동입력 스크립트
- src-tauri/capabilities : 권한. 외부 사이트(remote.json)는 save_cred/get_creds/visit 만 호출 가능

## 다음 작업 아이디어
비밀번호 내보내기, 마스터 비밀번호, 시크릿 모드, 단축키(Ctrl+T/W)

## Windows 실행파일
- GitHub에 push하면 Actions(`build-windows`)가 빌드 → Actions 탭의 Artifacts에서 `GlassBrowser-windows` 다운로드
  - `glass-browser.exe` : 설치 없이 실행(포터블), `*-setup.exe` / `.msi` : 설치 파일
- 로컬(Windows)에서는 `npm install && npm run icon && npm run build`
- 다운로드 파일은 OS 기본 다운로드 폴더에 저장됩니다.
