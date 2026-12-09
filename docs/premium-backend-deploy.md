# Deploy backend `getPlaybackToken`

Cloud Function (Firebase, region `asia-southeast1`) that verifies an iOS purchase and returns a 2-hour signed Cloudflare Stream URL. Code: `functions/`. Project: `apphocdantranh` (Blaze).

> Repo công khai: **không** commit khóa ký, API token, account ID hay video UID. Tất cả nằm trong Firebase secret.

## 1. Cài công cụ và đăng nhập (máy của bạn)

```bash
cd functions && npm install
npx firebase-tools login
```

## 2. Tạo khóa ký Cloudflare (một lần)

Cần API token Cloudflare quyền Account → Stream → Edit. Chạy lệnh trong `docs/premium-video-plan.md` mục A. Kết quả có `id` và `pem`. Private key chỉ hiện **một lần**, hãy lưu vào trình quản lý mật khẩu rồi xóa API token.

## 3. Đặt secret

```bash
npx firebase-tools functions:secrets:set CF_STREAM_KEY_ID      # dán "id" của khóa ký
npx firebase-tools functions:secrets:set CF_STREAM_PEM         # dán nguyên chuỗi "pem" (đã là base64)
npx firebase-tools functions:secrets:set PREMIUM_CATALOG       # dán JSON bên dưới
```

```json
{"su_thanh_hoa":{"productId":"song_suthanhhoa_combo","videoUID":"<VIDEO_UID>","beatUID":"<BEAT_UID>"}}
```

## 4. Cấu hình Apple ID của app (để xác minh giao dịch Production)

Tạo `functions/.env` (đã git-ignore):

```
APPLE_APP_ID=<số Apple ID trong App Store Connect → App Information>
```

Chưa có thì chỉ nhận được giao dịch Sandbox (đủ cho TestFlight và App Review).

## 5. Deploy

```bash
npx firebase-tools deploy --only functions
```

## 6. Kiểm tra bảo mật Firestore

Hàm ghi collection `entitlements` bằng Admin SDK. Vào Firebase console → Firestore → Rules và chắc chắn **client không đọc/ghi được** `entitlements`. Repo không quản lý rules nên deploy này không đụng tới.

## Test

- Unit test: `cd functions && npm test` (13 test).
- Giao dịch của Xcode StoreKit local **không** qua được server, vì chữ ký là chứng chỉ local. Bản Debug dùng mock; muốn gọi server thật: thêm launch argument `-remotePlayback` và dùng giao dịch Sandbox/TestFlight.
