# Sách Cổ Tranh trong app (iOS + server): kế hoạch thực hiện

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Bán và đọc sách "Giáo trình Cổ Tranh" ngay trong app iOS, lật trang như sách thật, chỉ người đã mua mới tải được trang trả phí.

**Architecture:** Cloud Function mới `getBookAccess` kiểm tra giao dịch bằng phần kiểm tra chung tách từ `grant.ts`, rồi trả link tạm tới ảnh trang trong bucket R2 riêng tư. App tải trang, mã hóa và lưu trên máy, hiển thị bằng `UIPageViewController` kiểu page curl, bọc trong lớp chống chụp màn hình.

**Tech Stack:** Swift 5 / SwiftUI + UIKit, StoreKit 2, CryptoKit, iOS 26.0+; TypeScript, Firebase Functions (Node 22), vitest, `aws4fetch`.

**Spec:** `docs/superpowers/specs/2026-12-13-ebook-co-tranh-design.md`

## Global Constraints

- Repo GitHub **công khai**: không commit PDF gốc, trang 10–113, khóa R2, account ID. Chỉ bìa, trang đọc thử 1–9 và mục lục được vào repo.
- Book ID `co_tranh`; product ID `book_cotranh` (non-consumable, tắt Family Sharing); 113 trang; phiên bản `1`.
- R2: bucket `guzheng-books`, khóa đối tượng `co-tranh/v1/001.jpg` … `113.jpg`. Link tạm sống 3600 giây.
- Tối đa 3 máy mỗi lần mua, dùng `registerDevice` và `identifierForVendor` như Sứ Thanh Hoa.
- `getPlaybackToken` giữ nguyên đầu vào, đầu ra và mã lỗi.
- 2 trang khi `width >= WideLayout.twoPaneMinWidth` (600) **và** `width > height`.
- Zoom tối đa 5 lần. Đang zoom thì khóa lật trang.
- Mọi chữ trên màn hình có tiếng Việt và tiếng Anh theo cờ `isEnglish` sẵn có. Giá luôn lấy từ `Product.displayPrice`.
- Project đặt `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`: giải mã ảnh và ghi file phải chạy ngoài main actor.
- Target dùng file-system synchronized group: thêm file vào thư mục là tự vào target, không sửa `project.pbxproj` cho file nguồn.
- Nhánh làm việc: `feat/ebook-co-tranh`, tách từ `feat/ios-iphone-duo`. Chỉ `git add` đúng file của từng task, vì thư mục gốc có nhiều file chưa theo dõi của chủ dự án.

## Review Focus

1. Link tạm hết hạn khi đang tải dở → app tự xin link mới và tải tiếp, người dùng không thấy lỗi (Task 5).
2. Nhảy trang hoặc gập máy khi trang đang lật dở → không crash, dừng đúng trang đích (Task 7).
3. File trang lưu trên máy bị hỏng hoặc ghi dở → coi như chưa có và tải lại, không hiện trang trắng (Task 5).
4. Đang đọc trang 100 mà phiên bản sách mới ít trang hơn → mở ở trang cuối, không crash (Task 4).
5. Mua ngay tại trang mời mua sau trang 9 → vào thẳng trang 10, không phải đóng mở lại (Task 9).

---

### Task 1: Thử nghiệm lật trang + chống chụp màn hình (bỏ đi sau khi thử)

Trả lời câu hỏi rủi ro nhất trước khi xây phần còn lại. Không viết test, không giữ code.

**Files:** Create tạm: `HocDanTranh-Guzheng-DanThanh/HocDanTranh-Guzheng-DanThanh/Views/Book/_Spike.swift`

- [ ] **Step 1:** Tạo nhánh `feat/ebook-co-tranh`.
- [ ] **Step 2:** Dựng màn hình thử mở bằng launch argument `-bookSpike`: `UIPageViewController(.pageCurl)` với 9 trang đọc thử, mỗi trang nằm trong `UIScrollView` zoom được, cả bộ đặt trong lớp hiển thị lấy từ `UITextField` có `isSecureTextEntry = true`.
- [ ] **Step 3:** Giả lập: kiểm tra lật, zoom, 2 trang trên iPhone Duo mở ra và iPad ngang.
- [ ] **Step 4:** **Máy thật** (cần iPhone của chủ dự án): chụp màn hình khi đứng yên, khi đang lật, khi đang zoom; quay màn hình. Đạt khi ảnh chụp không có nội dung trang và lật không giật.
- [ ] **Step 5: Cổng quyết định.** Nếu lớp bảo mật làm hỏng hiệu ứng lật hoặc ảnh chụp vẫn ra trang: dừng, báo chủ dự án chọn. Nếu đạt: ghi kết quả vào cuối file này, xóa `_Spike.swift`.

### Task 2: Server: tách phần kiểm tra mua hàng và cấp quyền sách

**Files:**
- Create: `functions/src/entitlement.ts`, `functions/src/books.ts`, `functions/test/books.test.ts`
- Modify: `functions/src/grant.ts`

**Interfaces:**
- Produces trong `entitlement.ts` (chuyển `GrantError`, `ErrorCode`, `VerifiedTransaction`, `watermarkFor` sang đây; `grant.ts` export lại để import cũ vẫn chạy):

```ts
export interface EntitlementDeps { bundleId: string; platform?: "ios" | "android";
  verify: (signedTransaction: string, productId: string) => Promise<VerifiedTransaction>;
  loadDevices: (id: string) => Promise<string[]>; saveDevices: (id: string, d: string[]) => Promise<void>; }
export function checkEntitlement(d: EntitlementDeps,
  i: { productId: string; signedTransaction: string; deviceId: string }): Promise<{ watermarkID: string }>;
```

- Produces trong `books.ts`:

```ts
export interface Book { productId: string; version: number; pageCount: number; prefix: string }
export const BOOKS: Record<string, Book>; // co_tranh: book_cotranh, 1, 113, "co-tranh"
export const pageKey: (b: Book, page: number) => string; // "co-tranh/v1/007.jpg"
export const tocKey: (b: Book) => string;                // "co-tranh/v1/toc.json"
export interface BookDeps extends EntitlementDeps { signKey: (key: string) => Promise<string> }
export interface BookAccess { version: number; pageCount: number; pageURLs: string[]; tocURL: string;
  watermarkID: string; expiresInSeconds: number }
export function grantBook(d: BookDeps, i: { bookId: string; signedTransaction: string; deviceId: string }): Promise<BookAccess>;
```

- [ ] **Step 1: Viết test thất bại** trong `books.test.ts`, dùng `deps()` cùng kiểu với `grant.test.ts`, `signKey: async k => "signed:" + k`:

```ts
it("signs every page of the purchased book, in order", async () => {
  const r = await grantBook(deps(), input);
  expect(r).toMatchObject({ version: 1, pageCount: 113, expiresInSeconds: 3600 });
  expect(r.pageURLs).toHaveLength(113);
  expect(r.pageURLs[0]).toBe("signed:co-tranh/v1/001.jpg");
  expect(r.pageURLs[112]).toBe("signed:co-tranh/v1/113.jpg");
  expect(r.tocURL).toBe("signed:co-tranh/v1/toc.json");
  expect(r.watermarkID).toMatch(/^[0-9a-f]{8}$/);
});
```

  Thêm các ca: giao dịch của `song_suthanhhoa_combo` → `permission-denied`; có `revocationDate` → `permission-denied`; `verify` ném lỗi → `unauthenticated`; máy thứ 4 → `resource-exhausted`; `bookId` lạ → `not-found`; thiếu `signedTransaction` hoặc `deviceId` → `invalid-argument`; mọi ca bị từ chối đều **không** gọi `signKey`.
- [ ] **Step 2:** `cd functions && npm test` → `books.test.ts` FAIL, các test cũ PASS.
- [ ] **Step 3:** Viết `entitlement.ts`, `books.ts`; cho `grantPlayback` gọi `checkEntitlement`.
- [ ] **Step 4:** `npm test && npm run build` → tất cả PASS, **không sửa** `grant.test.ts`.
- [ ] **Step 5:** Commit `feat(functions): grant access to purchased books`.

### Task 3: Server: ký link R2 và mở hàm `getBookAccess`

**Files:**
- Create: `functions/src/r2.ts`, `functions/test/r2.test.ts`, `docs/book-backend-deploy.md`
- Modify: `functions/src/index.ts`, `functions/package.json` (thêm `aws4fetch`)

**Interfaces:**
- Consumes: `grantBook`, `BookDeps`.
- Produces: `makeR2Signer(o: { accountId: string; accessKeyId: string; secretAccessKey: string; bucket: string; ttlSeconds: number }): (key: string) => Promise<string>`; callable `getBookAccess` (region `asia-southeast1`, `maxInstances: 10`), nhận `{ bookId, signedTransaction, deviceId, platform? }`, trả `BookAccess`.

- [ ] **Step 1: Test thất bại:** link có host `<accountId>.r2.cloudflarestorage.com`, path `/guzheng-books/co-tranh/v1/001.jpg`, có `X-Amz-Expires=3600`, có `X-Amz-Signature`, và không chứa `secretAccessKey`.
- [ ] **Step 2:** `npm test` → FAIL.
- [ ] **Step 3:** Viết `makeR2Signer` bằng `AwsClient.sign` của `aws4fetch` với `signQuery: true`, service `s3`, region `auto`.
- [ ] **Step 4:** Thêm `getBookAccess` vào `index.ts`. Secret mới: `R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`. Phần chọn platform, verifier và đọc/ghi `entitlements` dùng chung với `getPlaybackToken` qua một hàm trong `index.ts`, không chép lại.
- [ ] **Step 5:** `npm test && npm run build` → PASS.
- [ ] **Step 6:** Viết `docs/book-backend-deploy.md`: cách tạo khóa R2 **Object Read only** cho riêng bucket `guzheng-books`, ba lệnh `functions:secrets:set`, lệnh deploy, cách kiểm tra.
- [ ] **Step 7:** Commit `feat(functions): getBookAccess with presigned R2 pages`.
- [ ] **Step 8: Cần chủ dự án:** tạo khóa, nhập secret, đồng ý deploy. Sau deploy, gọi hàm với giao dịch giả → phải nhận `UNAUTHENTICATED`; kiểm tra Sứ Thanh Hoa vẫn phát được.

### Task 4: iOS: target test, dữ liệu sách, mục lục và quy tắc chia trang

**Files:**
- Create: `…/Models/Book.swift`, `…/Models/BookLayout.swift`, `…/Resources/Book/toc.json`, `…/Resources/Book/preview-001.jpg` … `preview-009.jpg`, asset `BookCover`
- Create: `HocDanTranh-Guzheng-DanThanh/GuzhengTests/BookLayoutTests.swift`, `BookTOCTests.swift`
- Modify: `project.pbxproj` và scheme, chỉ để thêm target test `GuzhengTests`

(`…` = `HocDanTranh-Guzheng-DanThanh/HocDanTranh-Guzheng-DanThanh`)

**Interfaces:**
- Produces:

```swift
struct Book { let id, productID, title: String; let pageCount, previewPageCount: Int; static let coTranh: Book }
struct BookTOCEntry: Codable, Hashable, Identifiable { enum Level: String, Codable { case lesson, item }
  let title: String; let page: Int; let level: Level }
enum BookTOC { static func bundled() -> [BookTOCEntry]
  static func current(in: [BookTOCEntry], page: Int) -> BookTOCEntry? }  // mục cuối cùng có page <= trang
struct BookLayout: Equatable { let pageCount: Int; let isSpread: Bool
  init(pageCount: Int, size: CGSize)
  func visiblePages(at page: Int) -> [Int?]   // nil = mặt trong bìa
  func clamp(_ page: Int) -> Int }
```

- [ ] **Step 1:** Thêm target `GuzhengTests` (unit test, host là app) và một test rỗng; chạy `xcodebuild test` trên iPhone 18 Pro → PASS.
- [ ] **Step 2: Test thất bại** cho `BookLayout`:

```swift
#expect(BookLayout(pageCount: 113, size: .init(width: 402, height: 874)).visiblePages(at: 5) == [5])
let open = BookLayout(pageCount: 113, size: .init(width: 900, height: 640))
#expect(open.visiblePages(at: 1) == [nil, 1])
#expect(open.visiblePages(at: 2) == [2, 3])
#expect(open.visiblePages(at: 3) == [2, 3])
#expect(open.visiblePages(at: 113) == [112, 113])
#expect(!BookLayout(pageCount: 113, size: .init(width: 820, height: 1180)).isSpread)
#expect(open.clamp(0) == 1)
#expect(BookLayout(pageCount: 90, size: .init(width: 402, height: 874)).clamp(100) == 90)
```

- [ ] **Step 3: Test thất bại** cho mục lục: trang tăng dần hoặc bằng nhau, mọi trang trong 1…113; có `(1) Hoa` → 10, `Đại Ngư` → 70, `Bài học thứ 11` → 84, `(17) Trăng lặng phía tây con sông` → 107; không có mục nào tên "Bài học thứ 10"; `current(page: 71)` là `Đại Ngư`.
- [ ] **Step 4:** Tạo `toc.json` từ trang 110–112 của PDF. Dòng ghi nhiều số trang lấy số đầu tiên. Dòng "Bài học thứ…" là `lesson`, còn lại là `item`. Đối chiếu bằng mắt với ba trang mục lục.
- [ ] **Step 5:** Thêm bìa từ `MatTruoc.jpg` và trang 1–9 rộng 1200 px. Kiểm tra `git status` không có trang nào từ 10 trở đi.
- [ ] **Step 6:** Viết `Book`, `BookTOC`, `BookLayout` → test PASS.
- [ ] **Step 7:** Commit `feat(ios): book catalogue, contents and page layout`.
- [ ] **Step 8: Cần chủ dự án đồng ý:** upload `toc.json` lên `co-tranh/v1/toc.json`.

### Task 5: iOS: lấy quyền, tải và lưu trang có mã hóa

**Files:**
- Create: `…/Managers/BookAccessService.swift`, `…/Managers/BookPageStore.swift`, `GuzhengTests/BookPageStoreTests.swift`
- Modify: `…/Managers/PlaybackService.swift` (tách phần gọi Cloud Function và lấy JWS ra dùng chung)

**Interfaces:**
- Produces:

```swift
struct BookAccess: Codable { let version, pageCount: Int; let pageURLs: [URL]; let tocURL: URL
  let watermarkID: String; let expiresInSeconds: Int }
protocol BookAccessService { func access(for book: Book) async throws -> BookAccess }   // lỗi: PlaybackError
enum BookPageError: Error { case offline, unavailable }
actor BookPageStore {
  init(book: Book, service: BookAccessService, session: URLSession, directory: URL, key: SymmetricKey)
  func imageData(page: Int) async throws -> Data
  func prefetch(around page: Int) async          // trang hiện tại, 4 trang sau, 2 trang trước
  func downloadAll() async                        // tải nền phần còn lại, tối đa 3 trang cùng lúc
  func manifest() async throws -> (version: Int, pageCount: Int, toc: [BookTOCEntry], watermarkID: String)
  func removeAll() throws }
```

- [ ] **Step 1: Test thất bại** với `URLProtocol` giả và thư mục tạm:
  - tải một lần, lần sau đọc từ máy và không gọi mạng;
  - file trên máy không chứa đầu file JPEG `FF D8 FF`;
  - link trả 403 → gọi `access` lại đúng một lần rồi thành công;
  - file bị cắt còn nửa → tải lại và trả dữ liệu đúng;
  - hai yêu cầu cùng một trang cùng lúc → chỉ một lượt tải;
  - mất mạng, trang chưa có → `BookPageError.offline`;
  - mất mạng, đã có đủ → `manifest()` và `imageData` đều chạy;
  - server trả `version` 2 → xóa trang của bản 1;
  - `removeAll()` → thư mục trống.
- [ ] **Step 2:** Chạy test → FAIL.
- [ ] **Step 3:** Viết `BookPageStore`: AES-GCM, ghi file kiểu atomic, thư mục `Application Support/Books/co_tranh/v<version>/`, đánh dấu không sao lưu iCloud. Khóa 256-bit trong Keychain, mức `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`.
- [ ] **Step 4:** Viết `RemoteBookAccessService` gọi `getBookAccess`, và `MockBookAccessService` (chỉ DEBUG) vẽ trang giả có số trang lớn, vì trang thật không được vào repo. Chọn bản nào theo cờ `-remotePlayback` như hiện có.
- [ ] **Step 5:** Test PASS; build app và phát thử Sứ Thanh Hoa bằng bản mock để chắc phần tách không làm hỏng.
- [ ] **Step 6:** Commit `feat(ios): encrypted offline store for purchased book pages`.

### Task 6: iOS: sản phẩm `book_cotranh`

**Files:**
- Modify: `…/Managers/PaymentManager.swift`, `…/DanThanhStore.storekit`
- Test: `GuzhengTests/BookPurchaseTests.swift` (dùng `SKTestSession`)

**Interfaces:**
- Produces: `IAPProductID.bookCoTranh = "book_cotranh"` (có trong `all`); `func hasPurchased(_ book: Book) -> Bool`, chỉ dựa vào product của sách, **không** tính `lifetimeAll`; tôn trọng `debugForceLocked` và `-simulatePurchased`.

- [ ] **Step 1: Test thất bại:** mua → `hasPurchased(.coTranh)` đúng; chỉ có `lifetime_all_2990k` → sai; hoàn tiền → sai và `BookPageStore.removeAll()` được gọi.
- [ ] **Step 2:** Chạy → FAIL.
- [ ] **Step 3:** Thêm sản phẩm (giá trong file `.storekit` 149000). `ownedTitles()` thêm tên sách. Chỉ xóa trang đã tải khi `Transaction.latest(for:)` có `revocationDate`, không xóa chỉ vì danh sách quyền đang trống.
- [ ] **Step 4:** Test PASS. Commit `feat(ios): book_cotranh in-app purchase`.

### Task 7: iOS: lật trang và zoom

**Files:**
- Create: `…/Views/Book/PageCurlView.swift`, `…/Views/Book/BookPageController.swift`, `…/Views/Book/SecureContainerView.swift`
- Test: `GuzhengTests/PageCurlTests.swift`

**Interfaces:**
- Consumes: `BookLayout`, kết quả Task 1.
- Produces:

```swift
enum BookPageContent { case insideCover, page(Int), paywall }
struct PageCurlView: UIViewControllerRepresentable {
  @Binding var page: Int; let layout: BookLayout; let lastReadablePage: Int; let watermarkID: String?
  let loadPage: (Int) async throws -> UIImage; let onTap: () -> Void; let paywall: () -> AnyView }
struct SecureContainer<Content: View>: View { init(isProtected: Bool, @ViewBuilder content: () -> Content) }
```

- [ ] **Step 1: Test thất bại** trên coordinator: trang kế sau 5 ở chế độ 1 trang là 6; trước trang 1 là `nil`; sau `lastReadablePage` 9 là paywall, sau paywall là `nil`; gọi nhảy tới 50 rồi 80 khi đang lật → kết thúc ở 80; đổi `layout` từ 1 sang 2 trang khi đang ở 51 → hiện 50 | 51.
- [ ] **Step 2:** Chạy → FAIL.
- [ ] **Step 3:** Viết `PageCurlView`: `.pageCurl`, gáy `.mid` và `isDoubleSided` khi 2 trang. Đổi layout thì tạo lại page controller (`spineLocation` không đổi được khi gập máy). Yêu cầu nhảy trang đến lúc đang lật được giữ lại, chỉ giữ yêu cầu cuối.
- [ ] **Step 4:** Viết `BookPageController`: `UIScrollView` 1×–5×, nhấp đúp phóng 2,5× tại điểm chạm hoặc về 1×; khi `zoomScale > 1` tắt gesture lật. Trang lỗi hiện lý do và nút Thử lại ngay tại trang. Mã chìm mờ 12%, chéo, lặp trên trang trả phí.
- [ ] **Step 5:** Chặn tải về: ảnh không có context menu, kéo thả, Live Text hay chia sẻ; kể cả trang đọc thử.
- [ ] **Step 6:** Viết `SecureContainer` theo kết quả Task 1. Nếu không lấy được lớp bảo mật thì hiển thị nội dung bình thường, không để màn hình trắng. Khi `ScreenCapture.isCaptured` thì che trang, dùng cùng lời báo với video.
- [ ] **Step 7:** Test PASS. Commit `feat(ios): page-curl reader with zoom and capture protection`.

### Task 8: iOS: màn hình đọc, thanh kéo, mục lục

**Files:**
- Create: `…/Views/Book/BookReaderView.swift`, `…/Views/Book/BookTOCView.swift`, `…/ViewModels/BookReaderModel.swift`
- Test: `GuzhengTests/BookReaderModelTests.swift`

**Interfaces:**
- Consumes: `BookPageStore`, `PageCurlView`, `BookTOC`, `PaymentManager.hasPurchased(_:)`.
- Produces: `@Observable final class BookReaderModel { init(book: Book, store: BookPageStore, isOwned: Bool, defaults: UserDefaults); var page: Int; var toc: [BookTOCEntry]; var lastReadablePage: Int; func jump(to: Int); func unlock() }`; `BookReaderView(book: Book)`; khóa lưu trang `"book.co_tranh.lastPage"`.

- [ ] **Step 1: Test thất bại:** đang ở 42, mở lại vẫn 42; `jump(to: 500)` → 113; chưa mua `jump(to: 50)` → tới trang mời mua; trang lưu 100 với sách 90 trang → 90; đọc thử không ghi đè trang đã lưu của bản đã mua.
- [ ] **Step 2:** Chạy → FAIL, viết model → PASS.
- [ ] **Step 3:** Giao diện: chạm một lần hiện/ẩn thanh công cụ; nút đóng; nút Mục lục; thanh kéo kèm số trang và tên bài, chỉ nhảy khi thả tay; chạm số trang để gõ số. Mục lục thụt dòng bài nhạc dưới bài học; chưa mua thì mục sau trang 9 có ổ khóa.
- [ ] **Step 4:** VoiceOver: mỗi trang đọc "Trang N, tên bài"; có nút trang trước và trang sau. "Giảm chuyển động" thì đổi trang không cuộn giấy.
- [ ] **Step 5:** Kiểm tra trên giả lập: iPhone 18 Pro, iPad ngang và dọc, iPhone Duo đóng, mở, gập khi đang ở trang 51. Chụp ảnh từng trường hợp.
- [ ] **Step 6:** Commit `feat(ios): book reader screen with contents and scrubber`.

### Task 9: iOS: quyển sách ở tab Sheet, mua và đọc thử

**Files:**
- Create: `…/Views/Book/TiltedBookView.swift`, `…/Views/Book/BookHeroCard.swift`, `…/Views/Book/BookPaywallPage.swift`
- Modify: `…/Views/SheetMusicView.swift` (phần `content`)

**Interfaces:**
- Consumes: `BookReaderView`, `PaymentManager`, asset `BookCover`.

- [ ] **Step 1:** `TiltedBookView` theo mẫu B đã duyệt: tỉ lệ 122×172, dày 9, nghiêng −7°, xoay ngang 32°, có gáy, mép giấy và bóng.
- [ ] **Step 2:** `BookHeroCard`: chưa mua hiện **Mua · giá** và **Đọc thử**; đã mua hiện **Đọc sách** hoặc **Đọc tiếp · trang N**; không có giá thì thay nút Mua bằng **Thử lại** và vẫn cho đọc thử. Dòng phụ: "113 trang · Đan Thanh".
- [ ] **Step 3:** Đưa card vào đầu danh sách trong `SheetMusicView`: cuộn cùng danh sách, ẩn khi `searchText` khác rỗng, vẫn hiện khi danh sách đang tải, trống hoặc lỗi.
- [ ] **Step 4:** Cảnh mở sách: xoay thẳng, phóng to, bìa mở, tổng dưới 1,5 giây; "Giảm chuyển động" thì mờ dần.
- [ ] **Step 5:** `BookPaywallPage` sau trang 9: giá, "Mua một lần, đọc trên tối đa 3 thiết bị", "Mua trên iPhone/iPad không mở được trên Android", nút Mua và Khôi phục. Mua xong gọi `unlock()` và sang trang 10. Nếu server lỗi sau khi đã trả tiền: "Đã mua thành công. Sách sẽ tải lại khi có kết nối", không hiện nút Mua nữa.
- [ ] **Step 6:** Kiểm tra trên giả lập với StoreKit local: đọc thử → trang mời mua → mua → trang 10; hủy mua; khôi phục; tắt mạng; danh sách sheet lỗi. So ảnh chụp với mẫu B.
- [ ] **Step 7:** Commit `feat(ios): sell the book from the Sheet tab`.

### Task 10: Kiểm tra tổng và chuẩn bị phát hành

**Files:** Create: `docs/release-notes/v1.5.0.md`; Modify: số phiên bản `1.5.0`, build `14`; `PrivacyInfo.xcprivacy`

- [ ] **Step 1:** Chạy toàn bộ test iOS và `functions` → PASS.
- [ ] **Step 2:** `PrivacyInfo.xcprivacy` đang khai không thu thập dữ liệu, trong khi app gửi mã máy. Khai lại mã thiết bị và lịch sử mua hàng cho đúng.
- [ ] **Step 3: Cần chủ dự án:** tạo `book_cotranh` trên App Store Connect với giá đã chốt; đồng ý đưa bản thử lên TestFlight.
- [ ] **Step 4:** Máy thật qua TestFlight, server thật: mua, mở đủ 113 trang đúng thứ tự, bấm thử mọi mục trong mục lục, đọc ở chế độ máy bay, chụp và quay màn hình, nhấn giữ và kéo trang, mở trên máy thứ hai.
- [ ] **Step 5:** Ghi kết quả vào `v1.5.0.md`. Gửi duyệt sản phẩm cùng bản app chỉ khi chủ dự án đồng ý.

## Kết quả thử chặn chụp trên iPhone Duo thật (2026-12-13)

Chụp màn hình trong (đang mở) bằng `devicectl device capture screenshot --display-unique-id …`:

- Đối chứng, chưa mua, trang 1: ảnh có đủ nội dung.
- Đã mua, trang 5 và 51: ảnh chỉ có nền và thanh điều khiển, không có nội dung trang.
- Chưa thử: bấm nút chụp trên máy, quay màn hình, màn hình ngoài khi gập.
