# Premium video: kế hoạch & tiến độ

Cập nhật: 2026-12-09 (làm trên Windows, tiếp tục trên MacBook).
Nhánh: `feat/ios-iphone-duo`. Phạm vi: bán gói **Sứ Thanh Hoa** (video hướng dẫn đầy đủ + beat) bằng IAP, mỗi nền tảng mua riêng.

> Repo này **công khai**. Không bao giờ commit: API token Cloudflare, khóa ký Stream (`cf-stream-key.json`), Access Key R2, keystore. Account ID và video UID cũng **không** để trong file này; lấy từ dashboard Cloudflare (xem mục 2).

---

## 1. Quyết định đã chốt

| Chủ đề | Quyết định |
|---|---|
| Lưu video | **Cloudflare Stream**, gói **Starter Bundle $5/tháng** (1.000 phút lưu, 5.000 phút phát). Nâng lên DRM (Bunny MediaCage Enterprise, $99/tháng + $0.005/license) khi video bị lộ hoặc doanh thu đủ lớn |
| Lưu beat | Cũng đưa lên **Stream** dưới dạng MP4 hình nền tĩnh + âm thanh AAC. Không dùng Google Drive (link không phát thẳng được, bị giới hạn lượt tải). R2/Firebase Storage là phương án dự phòng |
| Mua hàng | IAP **riêng từng nền tảng** (StoreKit 2 / Play Billing), không mở khóa chéo, chưa cần đăng nhập |
| Chống phát tán | Signed URL ngắn hạn từ server, `FLAG_SECURE` (Android), `isCaptured` (iOS), watermark logo tĩnh + ID động ẩn danh |
| Watermark | Video đã có sẵn chữ `hocdantranh.vn` (tĩnh). Thêm ID động theo từng người mua |
| Bản quyền | Cần rà soát giấy phép nội dung trước khi bán (xem mục 6) |

## 2. Tài nguyên đã tạo trên Cloudflare

| | Ở đâu lấy |
|---|---|
| Account ID | Cloudflare dashboard → Stream (hoặc URL của dashboard). Ghi trong trình quản lý mật khẩu / ghi chú riêng |
| Video UID (full tutorial, 1080×1920, 23 phút 47 giây) | Stream → Videos → bấm vào video → Video UID |
| Beat UID (3 phút 37 giây, MP4 hình tĩnh) | Stream → Videos → bấm vào video → Video UID |
| Signed URLs | **Đã bật** cho cả hai (kiểm tra 2026-12-09: không có token trả 401 ở `.m3u8` và `.mpd`) |

Hai UID và Account ID có ghi trong cuộc trò chuyện Claude Code ngày 2026-12-09. Nếu chấp nhận để lộ chúng trên repo công khai, có thể thêm lại; mặc định không thêm.

URL phát có token (không cần customer code):
`https://videodelivery.net/<TOKEN>/manifest/video.m3u8` (TOKEN thay cho UID, do Cloud Function cấp).

File gốc nằm trên máy Windows, `C:\Users\Admin\Desktop\Upload` (không có trong repo): `guzheng-premium-su-thanh-hoa_v1.mp4` (1,5 GB), `THANH HOA SU BEAT TONE D.wav`, `su-thanh-hoa-beat-tone-d.m4a`, `su-thanh-hoa-beat-tone-d.mp4`.

## 3. Việc cần làm (theo thứ tự)

### A. Việc bạn tự làm (cần tài khoản/thẻ)
- [ ] Tạo **API token Cloudflare** (quyền Account → Stream → Edit), rồi tạo khóa ký bằng lệnh PowerShell:
  ```powershell
  $h = @{ Authorization = "Bearer <TOKEN>" }; Invoke-RestMethod -Method Post -Uri "https://api.cloudflare.com/client/v4/accounts/<ACCOUNT_ID>/stream/keys" -Headers $h | ConvertTo-Json -Depth 5 | Set-Content -Encoding utf8 "$env:USERPROFILE\cf-stream-key.json"
  ```
  Private key chỉ hiện **một lần**, hãy sao lưu vào trình quản lý mật khẩu. Xong thì xóa API token.
- [ ] Nâng Firebase lên gói **Blaze** (Cloud Functions cần). Đặt Budget alert khoảng $5 ở Google Cloud Billing.
- [ ] Tạo sản phẩm IAP: App Store Connect (non-consumable `song_suthanhhoa_combo`) và Play Console. Giá: tự quyết.
- [ ] **Rà soát giấy phép** nội dung của gói premium trước khi bán (xem mục 6).

### B. Phía app (làm được trên Mac, không cần backend)
- [ ] `Managers/PaymentManager.swift`: thêm `song_suthanhhoa_combo` vào `IAPProductID` và `IAPProductID.all` (hiện **thiếu**, nên `loadProducts()` không lấy được sản phẩm của `PremiumSong`).
- [ ] `Models/PremiumSong.swift`: thay `fullVideoID`/`beatURL` bằng mã bài (`songId`), UID thật nằm trên server. Nút mua gọi `PaymentManager.purchase(song.productID)`.
- [ ] `Views/PremiumSongDetailView.swift`: nối nút mua (hiện chỉ có comment `Phase 3`), thêm trạng thái "đã mua" và màn xem video + beat.
- [ ] `Managers/VideoManager.swift`: bỏ URL giả `customer-\(videoID)…`; gọi Cloud Function lấy signed URL. Giữ `allowsExternalPlayback = false`.
- [ ] `Views/Components/SecureVideoPlayer.swift`:
  - Đổi `watermarkEmail` sang ID ẩn danh (hash của `originalTransactionID`), vì code đã có TODO về việc này.
  - Nghe `UIScreen.capturedDidChangeNotification`, khi `isCaptured == true` thì pause và che video (hiện chưa có).
- [ ] `Utilities/FeatureFlags.swift`: bật `iapEnabled = true` **chỉ khi** gửi build kèm IAP đi duyệt (cờ này cố tình là compile-time, xem comment trong file).
- [ ] Android (thư mục `android/`): `FLAG_SECURE` cho màn phát video, Play Billing, gọi cùng Cloud Function. `FeatureFlags.IAP_ENABLED` tương ứng.
- [ ] Phát beat bằng AVPlayer từ signed URL của beat (MP4 hình tĩnh, ẩn phần hình).

### C. Backend (sau khi có Blaze + khóa ký)
Hiện repo **chưa có** `firebase.json` hay `functions/`.
- [ ] `firebase init functions` (Node/TypeScript), lưu khóa ký bằng Firebase secret (`firebase functions:secrets:set`).
- [ ] Cloud Function `getPlaybackToken(songId, transaction)`:
  1. iOS: xác minh JWS giao dịch với Apple App Store Server API. Android: xác minh purchase token với Google Play Developer API.
  2. Ghi quyền truy cập vào Firestore (client **không** được ghi). Collection này khóa hoàn toàn với client trong Firestore rules.
  3. Cấp token Stream ký bằng khóa ký, hạn 1–2 giờ, tuỳ chọn `accessRules` giới hạn quốc gia Việt Nam.
  4. Giới hạn 2–3 thiết bị mỗi lượt mua, giới hạn tần suất cấp token, đánh dấu bất thường (một lượt mua nhiều IP).
- [ ] Bảng ánh xạ `songId` → `videoUID`/`beatUID` nằm trong cấu hình server, không để trong collection `videos` công khai hay trong app.
- [ ] Firestore rules: collection quyền truy cập chỉ server ghi/đọc.

### D. Pháp lý và sau ra mắt
- [ ] Đăng ký bản quyền video bài giảng ở Cục Bản quyền tác giả (nhớ giữ file gốc, project dựng, mốc thời gian).
- [ ] Cân nhắc đăng ký nhãn hiệu "Đan Thanh" (Cục Sở hữu trí tuệ).
- [ ] Thêm điều khoản "không phát tán lại" vào Terms of Use. Tự tìm video bị đăng lại (Facebook, Zalo, TikTok, YouTube) và báo gỡ.
- [ ] Ghi chú cho reviewer App Store khi gửi build có IAP (xem `docs/release-notes/v1.3.0.md` để lấy mẫu).
- [ ] Khi lộ video hoặc đủ doanh thu: nâng lên DRM (FairPlay/Widevine).

## 4. Giới hạn cần nhớ

- Không có cách chặn tuyệt đối. Mục tiêu là làm khó và truy được nguồn.
- Signed URL chỉ chặn người **chưa mua**. Người đã mua vẫn có thể tải stream bằng công cụ trong lúc token còn hiệu lực. Chỉ DRM mới chặn được trường hợp này.
- iOS không có DRM nên chỉ **phát hiện** quay màn hình (`isCaptured`) rồi pause. Android `FLAG_SECURE` chặn thẳng cả chụp và quay.
- Gói Starter có 5.000 phút phát mỗi tháng, tương đương khoảng 250 lượt xem trọn video 23 phút. Vượt quá thì thêm khoảng $1 cho mỗi 1.000 phút.

## 5. Chi phí ước tính

| Khoản | Mức |
|---|---|
| Cloudflare Stream Starter | $5/tháng |
| Firebase Blaze | Có hạn mức miễn phí, đặt Budget alert |
| Bunny Enterprise DRM (nếu nâng) | $99/tháng + $0.005/license, tương đương khoảng 2,5 triệu đồng/tháng. Phải bán khoảng 20 gói/tháng chỉ để bù phí này |
| Apple/Google | Hoa hồng store (mức giảm cho nhà phát triển nhỏ, kiểm tra điều kiện hiện hành) |

## 6. Rà soát giấy phép nội dung

Chi tiết phân tích được giữ ngoài repo công khai. Các điểm cần xác nhận trước khi bán:

- Quyền sử dụng tác phẩm âm nhạc gốc (giai điệu, lời) cho bản hướng dẫn, sheet và beat. Tự đánh nhạc chỉ giúp tránh quyền của bản ghi âm, không xóa quyền của tác phẩm.
- Beat dùng trong gói bán phải có license thương mại.
- Hỏi luật sư sở hữu trí tuệ và/hoặc xin giấy phép nhà xuất bản. Phương án an toàn hơn: bài dân gian/hết hạn bản quyền hoặc bài tự sáng tác.

## 7. Câu hỏi còn mở

- Giá bán gói Sứ Thanh Hoa là bao nhiêu (ảnh hưởng tới việc có nên mua DRM)?
- Beat có để trong gói bán hay tặng kèm miễn phí (phụ thuộc giấy phép)?
- Có làm đăng nhập/mở khóa chéo iOS–Android sau này không (hiện chốt là không)?
