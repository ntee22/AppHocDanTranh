# Sách "Giáo trình Cổ Tranh" trong app: bản thiết kế

Ngày: 13/12/2026 · Trạng thái: **đã duyệt 13/12/2026** · Phạm vi đợt này: iOS và server. Android làm đợt sau.

Ký hiệu: **[Bạn chốt]** là điều bạn đã quyết. **[Đề xuất]** là lựa chọn của mình, bạn sửa được.

## 1. Vì sao làm

Học viên ở nước ngoài không mua được sách giấy bán ở Việt Nam. App sẽ bán bản điện tử, đọc ngay trong app với cảm giác như cầm sách thật.

**Thành công là:** người ở nước ngoài mua được bằng tài khoản App Store của họ, mở sách, lật trang, zoom rõ từng nốt và tìm được bài cần tập, kể cả khi không có mạng.

**Không làm trong đợt này:** ghi chú hoặc tô màu, tìm chữ trong sách, bán nhiều sách, đồng bộ trang đang đọc giữa các máy, phát nhạc kèm trang, bản Android.

**Coi như hỏng nếu:** người chưa mua xem được trang trả phí; người đã mua không mở được sách; lật trang bị giật; PDF gốc hoặc trang trả phí lọt vào repo GitHub (repo đang công khai).

## 2. Các cách đã cân nhắc

| Cách | Được | Mất |
|---|---|---|
| **A. Lật trang có sẵn của iOS** ✅ | Giấy cong theo ngón tay như iBook, hỗ trợ sẵn 2 trang | Android phải làm riêng |
| B. Tự vẽ hiệu ứng 3D | Tùy biến tối đa | Tốn công, dễ giật trên máy cũ |
| C. Trình đọc PDF có sẵn | Nhanh nhất | Không có cảm giác lật giấy, phải gửi cả PDF xuống máy |

**[Bạn chốt]** Cách A cho iOS. Android sau này lật 3D quanh gáy sách.

Nơi lưu: Cloudflare R2, vì đã dùng Cloudflare cho video và không tính phí băng thông tải xuống.

## 3. Quyển sách ở đầu tab Sheet

**[Bạn chốt]** Mẫu B: sách đứng nghiêng trong khung, bản mỏng.

```
 Sheet Guzheng
 [ Tìm sheet…              ]
 ┌──────────────────────────┐
 │  ╱▔▔▔▔╲   Giáo trình     │
 │ ╱ bìa ╱   Cổ Tranh       │
 │ ╲____╱    113 trang      │
 │           [Mua · giá]    │
 │           [Đọc thử]      │
 └──────────────────────────┘
 Các sheet hiện có…
```

- Bìa lấy từ `MatTruoc.jpg`, nghiêng khoảng 7°, xoay ngang khoảng 32°, thấy mép giấy mỏng và bóng đổ.
- Khung cuộn cùng danh sách sheet. Khi đang tìm kiếm thì ẩn đi. **[Đề xuất]**
- Khung vẫn hiện khi danh sách sheet đang tải hoặc tải lỗi, vì sách không phụ thuộc danh sách đó. **[Đề xuất]**
- Chưa mua: nút **Mua** kèm giá lấy từ App Store (tự đổi theo từng nước) và nút **Đọc thử**.
- Đã mua: một nút **Đọc tiếp · trang N**, lần đầu là **Đọc sách**.
- Bấm vào sách: chưa mua thì mở đọc thử, đã mua thì mở sách.
- Cảnh mở: sách xoay thẳng, phóng to, bìa mở ra, dưới 1,5 giây. Máy bật "Giảm chuyển động" thì chỉ mờ dần.
- Chữ có tiếng Việt và tiếng Anh như phần còn lại của app.

## 4. Màn hình đọc

### Lật trang

| Màn hình | Hiển thị | Mỗi lần lật |
|---|---|---|
| iPhone thường, máy gập đang đóng | 1 trang | 1 trang |
| Máy gập mở ra, iPad nằm ngang | 2 trang cạnh nhau | 1 tờ giấy, tức sang 2 trang kế tiếp |
| Máy gập mở hoặc iPad nhưng cầm dọc | 1 trang lớn | 1 trang |

- Quy tắc: 2 trang khi chiều rộng từ 600pt và rộng hơn cao, giống trình xem sheet hiện có (`WideLayout.twoPaneMinWidth`).
- Như sách thật, trang lẻ nằm bên phải: mặt trong bìa | 1, rồi 2 | 3, … 112 | 113.
- Gập, mở hoặc xoay máy giữa chừng thì vẫn ở đúng trang đang đọc.

### Zoom
- Chụm hoặc nhấp đúp để phóng, tối đa 5 lần. Nhấp đúp lần nữa để về vừa màn hình.
- Đang phóng thì kéo để di chuyển và **tạm khóa lật trang**.

### Nhảy tới trang
- Chạm một lần để hiện hoặc ẩn thanh công cụ.
- Thanh kéo ở dưới, kèm số trang và tên bài. Chạm vào số trang để gõ số.
- Nút **Mục lục**: danh sách bài học và bài nhạc theo trang 110–112, bấm là tới. Số in trong sách trùng số thứ tự trang, nên không phải quy đổi.
- Tự nhớ trang đang đọc trên máy.
- VoiceOver đọc được số trang và tên bài, có nút trang trước và trang sau.

### Đọc thử
- **[Bạn chốt]** Trang 1–9, tức phần giới thiệu tới hết trang mở đầu bài học 1, trước bài nhạc đầu tiên. Các trang này gắn sẵn trong app ở cỡ nhỏ hơn.
- Hết trang 9 là trang mời mua. Mục lục xem được đầy đủ, mục chưa mở có hình ổ khóa.

## 5. Mua hàng

- Mã sản phẩm **[Đề xuất]**: `book_cotranh`, loại mua một lần, dùng mãi. Mã không ghi giá để đổi giá tự do.
- **[Bạn chốt]** Giá 149.000₫.
- "Khôi phục giao dịch" trong Cài đặt khôi phục cả sách.
- Sách là sản phẩm riêng. Hiện app chỉ bán thêm bài Sứ Thanh Hoa, không có gói nào gồm sách.
- **[Bạn chốt]** Mỗi lần mua đọc được trên tối đa **3 máy**, dùng chung cách kiểm tra và mã máy với bài Sứ Thanh Hoa (`devices.ts`).
- Màn hình mua ghi rõ giới hạn này trước khi trả tiền.
- App không có tài khoản đăng nhập, nên mua trên iOS không tự mở trên Android. Ghi rõ ở màn hình mua.
- Được hoàn tiền thì sách khóa lại và app xóa các trang đã tải.

## 6. Server và lưu trữ

**Đã xong:** bucket `guzheng-books` (riêng tư), 113 ảnh tại `co-tranh/v1/001.jpg` đến `113.jpg`, rộng 1700 px, tổng 36 MB.

**Luồng mở sách:**

```
App  ── bằng chứng mua + mã máy ──▶  Cloud Function getBookAccess
                                      1. kiểm tra với Apple
                                      2. đúng sản phẩm, chưa hoàn tiền
                                      3. tối đa 3 máy
App  ◀── phiên bản, số trang, mục lục, link tạm, mã chìm ──
App  ── tải trang bằng link tạm ──▶  R2
```

- Hàm mới `getBookAccess`, không sửa cách gọi `getPlaybackToken`, để app cũ vẫn chạy. Phần kiểm tra mua hàng trong `grant.ts` tách ra dùng chung.
- Link tạm sống 1 giờ. Hết hạn giữa chừng thì app tự xin lại.
- Khóa đọc R2 chỉ có quyền đọc đúng bucket này, lưu trong Firebase Secrets, không nằm trong app hay repo.
- Sửa sách: tải bản mới lên `co-tranh/v2/` rồi đổi phiên bản trên server. App tự tải lại, không cần phát hành bản mới.
- Đổi số trang thì mục lục đổi theo, vì mục lục đi kèm từng phiên bản trên server.

**Trong app:**
- Tải trước trang đang đọc và vài trang kế, phần còn lại tải dần ở nền.
- Trang được mã hóa khi lưu, khóa nằm trong Keychain, không đưa vào iCloud Backup.
- Đủ trang thì đọc không cần mạng. Trang chưa có thì hiện nút Thử lại ngay tại trang đó.

## 7. Chống phát tán

**[Bạn chốt]** Chụp màn hình ngay trên máy thì ảnh không ra nội dung.

| | Chụp màn hình | Quay hoặc chiếu màn hình |
|---|---|---|
| iPhone, iPad | Ảnh trống | Che trang và hiện thông báo |
| Android (đợt sau) | Hệ thống chặn | Hình đen |

- iOS không có chức năng chính thức để chặn chụp, nên phải dùng lớp hiển thị bảo mật của ô mật khẩu. Cách này có thể hỏng khi iOS cập nhật.
- **Làm thử phần này đầu tiên trên máy thật**, cùng với lật trang và zoom, vì đây là chỗ rủi ro nhất. Nếu lớp bảo mật làm hỏng hiệu ứng lật trang thì dừng lại và báo bạn chọn.
- Nếu iOS sau này làm hỏng lớp chặn, sách vẫn phải đọc được bình thường.
- **[Bạn chốt]** Không tải được trang về máy: nhấn giữ không hiện menu Lưu ảnh, Sao chép hay Chia sẻ; không kéo ảnh ra app khác, không quét chữ trong ảnh, không có nút in hay xuất file. Áp dụng cho cả trang đọc thử.
- Trang lưu để đọc không mạng nằm trong vùng riêng của app và đã mã hóa, không hiện trong Ảnh hay Tệp.
- Mã chìm mờ trên mỗi trang trả phí, dùng lại mã ẩn danh 8 ký tự của video premium. Mã này tra ra được giao dịch, không lộ thông tin người mua. **[Bạn chốt]**
- Bìa và trang đọc thử vẫn chụp được. **[Bạn chốt]**
- Không chặn được người dùng máy khác chụp lại màn hình.

## 8. Khi có lỗi

| Tình huống | Người dùng thấy |
|---|---|
| Không có mạng, sách đã tải đủ | Đọc bình thường |
| Không có mạng, trang chưa tải | Báo cần mạng tại trang đó, có nút Thử lại |
| Mở trên máy thứ 4 | Báo đã dùng trên 3 máy và cách liên hệ hỗ trợ |
| App Store không trả về giá | Ẩn nút Mua, hiện Thử lại. Đọc thử vẫn mở được |
| Server lỗi sau khi đã trả tiền | Báo đã mua thành công, sẽ tải lại, không đòi mua lần nữa |

## 9. Kiểm tra trước khi phát hành

- **Server (test tự động):** chưa mua, sai sản phẩm, đã hoàn tiền, máy thứ 4, link hết hạn, và bài Sứ Thanh Hoa vẫn chạy như cũ.
- **Giả lập:** iPhone thường, iPhone Duo đóng và mở, iPad dọc và ngang. Gập máy khi đang đọc vẫn giữ trang.
- **Máy thật:** chụp và quay màn hình, nhấn giữ và kéo trang sách, độ mượt khi lật, mua thử qua TestFlight, đọc ở chế độ máy bay.
- **Nội dung:** đủ 113 trang, đúng thứ tự, mọi mục trong mục lục tới đúng trang.

## 10. Việc bạn cần làm

1. ~~Chốt giá bán~~ (149.000₫).
2. Tạo khóa R2 chỉ đọc cho bucket `guzheng-books` và nhập vào Firebase Secrets. Mình sẽ hướng dẫn từng bước, khóa không gửi qua chat.
3. Tạo sản phẩm `book_cotranh` trên App Store Connect và gửi duyệt cùng bản app mới.
4. Giữ PDF gốc ở Google Drive riêng và một ổ cứng ngoài.
5. Xem lại số bài: sách (cả nội dung lẫn mục lục) đi từ **bài học 9** sang thẳng **bài học 11**, không có bài 10. Nếu chỉ là đánh số nhầm thì giữ nguyên như sách giấy, mục lục trong app theo đúng sách.

## 11. Để người làm tự quyết

Cách chia file, tên lớp, thư viện ký link, số trang tải trước, thời lượng chính xác của hiệu ứng, và cách dựng sách nghiêng trong SwiftUI, miễn giống mẫu B đã duyệt.
