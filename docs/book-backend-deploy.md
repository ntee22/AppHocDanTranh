# Deploy `getBookAccess` (sách Cổ Tranh)

Cloud Function kiểm tra giao dịch `book_cotranh` rồi trả link tải tạm (1 giờ) tới từng trang trong bucket R2 riêng tư `guzheng-books`. Dùng chung project và cách xác minh với `getPlaybackToken`, xem `premium-backend-deploy.md`.

> Repo công khai: **không** commit khóa R2, account ID hay trang sách trả phí.

## 1. Tạo khóa R2 chỉ đọc

Cloudflare → **R2** → **Manage API tokens** → **Create API token**:

- Permissions: **Object Read only**
- Specify bucket: chỉ chọn **guzheng-books**

Trang kết quả hiện Access Key ID và Secret Access Key **một lần duy nhất**. Dán thẳng vào bước 2, không gửi qua chat.

## 2. Đặt secret

```bash
npx firebase-tools functions:secrets:set R2_ACCOUNT_ID --project apphocdantranh
npx firebase-tools functions:secrets:set R2_ACCESS_KEY_ID --project apphocdantranh
npx firebase-tools functions:secrets:set R2_SECRET_ACCESS_KEY --project apphocdantranh
```

`R2_ACCOUNT_ID` là chuỗi nằm ngay sau `dash.cloudflare.com/` trên thanh địa chỉ.

## 3. Deploy

```bash
npx firebase-tools deploy --only functions --project apphocdantranh
```

## 4. Kiểm tra

Giao dịch giả phải bị từ chối với `UNAUTHENTICATED`:

```bash
curl -s -X POST https://asia-southeast1-apphocdantranh.cloudfunctions.net/getBookAccess -H 'Content-Type: application/json' -d '{"data":{"bookId":"co_tranh","signedTransaction":"x","deviceId":"test"}}'
```

Mở app, phát thử Sứ Thanh Hoa để chắc `getPlaybackToken` vẫn chạy.

## Sửa nội dung sách

Upload đủ trang và `toc.json` vào `co-tranh/v2/`, tăng `version` (và `pageCount` nếu đổi) trong `functions/src/books.ts`, rồi deploy. App tự tải bản mới. Giữ lại `v1` ít nhất vài giờ, vì link đã cấp vẫn trỏ vào đó.
