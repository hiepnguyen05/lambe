# Kế hoạch tối ưu mobile LamBe

Ngày lập: 30/11/2026. Phạm vi: ứng dụng Flutter trong `mobile/`. Tài liệu này là kế hoạch và nhật ký đo; chưa xác nhận một thay đổi hiệu năng nào là hiệu quả trước khi đo lại trên thiết bị.

## Mốc hiện tại

Thiết bị đo: Realme RMX3261 (`1531132810CA1NAL`), chạy bằng `./run-rmx3261.ps1 --profile` với API qua ADB reverse. Mẫu timeline khoảng 7 giây ở màn đang mở, không bao gồm thao tác chuyển màn hoặc đặt đơn.

| Chỉ số | Mốc | Giới hạn diễn giải |
| --- | ---: | --- |
| UI frame p95 | 2,6 ms | Chỉ ở màn đang mở |
| Raster p95 | 8 ms | Một mẫu vượt 16,7 ms trong khoảng 418 khung hình |
| CPU khi app ở trước màn hình | 55–61% của một lõi, 3 mẫu | Chưa tách riêng hoạt ảnh nào gây ra |
| CPU khi app ở nền | 0–0,5% của một lõi, 3 mẫu | Xác nhận tải cao chủ yếu khi giao diện hiển thị |
| PSS bản profile | Khoảng 194 MiB | Thay đổi theo màn và bộ nhớ đệm |
| APK profile | 47.421.678 byte (45,2 MB) | Không thay cho kích thước bản release/AAB |

Log bản debug lúc khởi động từng ghi nhận 118 khung hình bị bỏ qua. Không dùng số này để đánh giá bản profile hoặc suy ra toàn bộ ứng dụng đều giật.

## Cách đo chung

1. Dùng cùng RMX3261, cùng bản build, tài khoản, dữ liệu thử và điều kiện mạng. Ghi rõ máy ở 60/90 Hz, pin, độ sáng, nhiệt độ và trạng thái sạc. Đo cả lần mở nguội và mở lại; không so lần đầu tải ảnh với lần đã có cache.
2. Mỗi hành trình thực hiện ít nhất 5 lần. Ghi trung vị và p95 cho thời gian thao tác; lưu Flutter DevTools Performance timeline cho UI/raster, Memory cho heap/ảnh, Network cho số request và byte tải. Dùng ADB lấy PSS/CPU ở cùng mốc thời gian.
3. Hành trình bắt buộc: mở app → trang chủ; cuộn trang chủ và feed có ảnh/video; mở dịch vụ → cấu hình → xác nhận đặt lịch; khách xem đơn/mini map; thợ online chờ đơn → nhận → di chuyển → thực thi; rời màn và đưa app về nền.
4. Với pin, đo phiên cố định 20–30 phút cho từng trạng thái thợ online rảnh/di chuyển và khách theo dõi. Dùng mức tiêu thụ pin hoặc năng lượng do Android ghi nhận cùng CPU/GPS/network; không suy ra mAh từ một mẫu CPU.
5. Thay một nhóm nguyên nhân mỗi lần, đo lại cùng kịch bản. Nếu kết quả nằm trong dao động giữa các lần đo, không giữ thêm độ phức tạp chỉ vì thay đổi có vẻ hợp lý.

## Đợt 1 — Hoạt ảnh và tải CPU khi màn tĩnh

**Bằng chứng:** khoảng 60 khung hình/giây ở màn đang mở và CPU 55–61% một lõi; khi đưa app về nền CPU giảm còn 0–0,5%. `LambeMascot` dùng ticker chạy liên tục (`lib/core/widgets/mascot/controllers/mascot_animation_controller.dart`); mini map có hoạt ảnh nhấp nháy (`lib/core/widgets/app_mini_map.dart`). Đây là các nghi vấn cần tách bằng phép đo, chưa phải kết luận về từng widget.

- Đo đối chứng trang chủ có/không có linh vật, màn có/không có mini map, feed có/không có video đang phát. Ghi CPU, số khung hình, raster p95 và nhiệt máy.
- Nếu linh vật chiếm phần lớn tải, chỉ cho các cử động trang trí chạy khi cần, nghỉ khi màn tĩnh; dừng đúng lúc ngoài vùng nhìn hoặc route không hiện. Không làm gián đoạn hoạt ảnh vị trí thợ khi cần theo dõi.
- Kiểm tra `TickerMode`, vòng đời app và việc hủy controller khi đổi tab, mở popup, về nền.
- Hoàn thành khi CPU màn tĩnh giảm vượt dao động đo, không tăng frame p95/p99 và không mất tương tác.

## Đợt 2 — Khởi động và phản hồi dữ liệu

**Bằng chứng:** `SplashNotifier.bootstrap` chờ cả xác thực và GPS tối đa 3 giây (`lib/features/shared/splash/presentation/providers/splash_notifier.dart`); `AddressNotifier` tự tải rồi splash gọi `fetchAddresses` thêm (`lib/features/shared/address/application/address_notifier.dart`). Log trên máy thật cho thấy hai request `/me/addresses` trong lượt mở app.

- Đo từ chạm biểu tượng đến lúc trang đầu thao tác được, chia thời gian auth, GPS, địa chỉ và dữ liệu trang chủ. Ghi cold/warm và mạng tốt/chậm.
- Hợp nhất việc tải địa chỉ thành một tác vụ dùng chung; giữ trạng thái cũ trong lúc làm mới nếu phù hợp. Xác nhận màn cần GPS tươi có thể tự cập nhật sau khi trang chính hiển thị.
- Với đặt lịch và chi tiết đơn, ghi waterfall API và timeline UI để xác định chờ server, chờ ảnh hay dựng widget. Chỉ mở phạm vi backend khi số đo chỉ đúng endpoint chậm.
- Hoàn thành khi hết request địa chỉ trùng, thời gian đến màn dùng được và p95 các thao tác chính giảm; không sai địa chỉ hay định tuyến vai trò.

## Đợt 3 — Tác vụ nền, GPS và thông báo

**Bằng chứng:** thợ online kiểm tra đơn dự phòng mỗi 5 giây (`lib/features/provider/workspace/application/provider_incoming_orders_notifier.dart`); điều phối vị trí có nhịp 10/20 giây (`lib/features/provider/location/application/provider_location_coordinator.dart`); điều phối thông báo làm mới mỗi 45 giây (`lib/features/shared/order_notifications/presentation/order_notification_coordinator.dart`). Các nhịp này có mục đích dự phòng, không được xóa chỉ vì thấy lặp.

- Đếm request/phút, byte/phút, thời gian GPS mở và CPU khi khách đứng yên, thợ online rảnh, thợ đang di chuyển, app ở nền.
- Đo độ trễ nhận đơn/thông báo khi SSE bình thường, mất kết nối rồi nối lại, và sau khi quay lại app. Chỉ điều chỉnh polling ở trạng thái đã có tín hiệu sự kiện đáng tin cậy.
- Giữ yêu cầu định vị và nhịp cập nhật tuyến đường đủ để khách theo dõi mượt; tách chính sách GPS online rảnh khỏi đang thực hiện đơn.
- Hoàn thành khi tiêu thụ tài nguyên giảm mà không tăng thời gian nhận đơn, không mất thông báo và không làm vị trí thợ bị cũ.

## Đợt 4 — Ảnh, video, bộ nhớ và dung lượng

**Điểm cần đo:** feed tải trước ảnh (`lib/features/shared/beauty_feed/presentation/screens/feed_screen.dart`), video tự phát có cơ chế kiểm tra hiển thị (`lib/features/shared/beauty_feed/presentation/widgets/feed_autoplay_video_player.dart`), ảnh địa phương được xem trước bằng `Image.file` (`lib/features/shared/beauty_feed/presentation/widgets/feed_composer_media_grid.dart`). Các luồng này đã có một số giới hạn; cần đo trước khi thay.

- Cuộn feed dài và quay lại nhiều lần; ghi PSS, Dart heap, image cache, số decoder và thời gian giải mã. Kiểm tra bộ nhớ có hạ sau khi rời màn.
- Nếu ảnh xem trước giải mã quá lớn, dùng kích thước giải mã phù hợp khung hiển thị; chỉ giữ video hiện trong vùng nhìn và tránh tải trước quá xa.
- Tạo size report của bản release/AAB theo ABI, native libraries, font và asset. So sánh với APK profile 45,2 MB chỉ như tham khảo, không đặt chỉ tiêu từ APK debug.
- Hoàn thành khi thao tác cuộn không giật do giải mã ảnh, bộ nhớ không tăng không giới hạn và kích thước phát hành giảm bằng thành phần được xác định rõ.

## Đợt 5 — Responsive và hồi quy

- Chạy ma trận rộng 320/360/412 px, chữ 1,0×/1,3×/2,0×, bàn phím mở, nội dung tiếng Việt dài và cả trạng thái tải/lỗi/trống.
- Ưu tiên trang chủ (lưới 4 cột), cấu hình và xác nhận đặt lịch, chi tiết/theo dõi đơn, màn thực thi của thợ, popup nhận đơn, feed và mini map.
- Ghi lỗi tràn, nút bị che, vùng chạm quá nhỏ, phải cuộn ngang; sửa theo ràng buộc màn thay vì thay hàng loạt kích thước cố định. Bổ sung widget tests cho trường hợp thật sự lỗi.
- Hoàn thành khi không còn overflow ở ma trận chính, các nút quan trọng nhìn thấy và thao tác được, các bài kiểm tra liên quan vẫn đạt.

## Nguyên tắc nghiệm thu và nhật ký

- Mỗi thay đổi ghi: hành trình, chế độ build, điều kiện đo, số lần chạy, số trước/sau, dao động, kết quả kiểm thử chức năng và quyết định giữ/bỏ.
- Không đánh đổi tính đúng của đơn hàng, độ trễ nhận việc, quyền GPS hay thông báo để lấy chỉ số đẹp.
- Sau mỗi đợt, kiểm tra lại đặt ngay/đặt trước, thông báo mở app, hai vai trò, mini map và chuyển foreground/background.
- Chỉ triển khai tối ưu backend khi waterfall chứng minh phần lớn thời gian ở server; lập kế hoạch riêng cho endpoint đó.

## Tiến độ thực hiện (01/12/2026)

| Hạng mục | Thay đổi | Kiểm chứng |
| --- | --- | --- |
| Hoạt ảnh linh vật | Ticker chạy thành các đợt 2,5 giây, nghỉ 6 giây; chạm sẽ đánh thức ngay | Bài kiểm thử red → green. Trên RMX3261 khi app hiện: CPU có mẫu 0–0,5% xen các đợt 25–50%, thay cho mốc 55–61% liên tục. UI p95 2,6 ms, raster p95 7,2 ms trong mẫu profile sau sửa. |
| Splash và địa chỉ | Splash không đợi GPS; khởi tạo provider địa chỉ một lần, để màn cần GPS tự lấy | Bài kiểm thử địa chỉ 2 → 1 lần tải và splash GPS 1 → 0 đều red → green. Bản profile đã khởi chạy trên RMX3261; chế độ này không bật log request của Dio nên chưa xác nhận lại số request thực tế trên thiết bị. |
| Responsive trang chủ | Lưới danh mục chuyển sang 2 cột khi màn hẹp/chữ lớn; tiêu đề tự xuống dòng | Bài kiểm thử 320 px, chữ 2× tái hiện overflow rồi đạt sau sửa. |
| Responsive đặt lịch | Trường tên và số điện thoại xếp dọc khi không đủ chỗ; tiêu đề co giãn | Bài kiểm thử 320 px, chữ 2× tái hiện overflow rồi đạt sau sửa. |
| Ảnh xem trước bài đăng | Giải mã ảnh địa phương gần kích thước hiển thị: một ảnh theo bề rộng màn, lưới hai/ba cột theo bề rộng ô | Bài kiểm thử mới thất bại trước sửa, đạt sau sửa; cả 4 bài kiểm thử màn soạn bài đạt. Chưa đo mức giảm PSS khi soạn bài thật. |
| Dung lượng Android | Tạo báo cáo APK release ARM64 bằng URL API giả chỉ phục vụ phân tích | APK nén 26,7 MB; `lib/arm64-v8a` khoảng 23 MB, `classes.dex` khoảng 2 MB, Flutter assets 358 KB. Font Material Icons đã được rút còn 47,8 KB. Chưa có căn cứ để bỏ thư viện hoặc asset mà không ảnh hưởng chức năng. Bản đo này không dùng để phát hành. |

`flutter analyze --no-pub`: không có lỗi. Toàn bộ `flutter test --no-pub`: 702 bài đạt, 3 bài lỗi ở guided tour, hồ sơ công khai và điều hướng đặt dịch vụ từ hồ sơ; cả ba vẫn lỗi khi chạy riêng. Chưa thay đổi ba luồng này trong đợt tối ưu.

Mẫu CPU của bản profile mới trên RMX3261 khi LamBe đang ở trước màn hình: 0%, 46,5%, 26,5%, 0,5%, 0,5% trong 5 lần lấy mẫu cách nhau 2 giây. Đây là dấu hiệu có khoảng nghỉ hoạt ảnh, chưa đủ để kết luận thời lượng pin hoặc so sánh chính xác mức tiêu thụ trung bình. Chưa điều chỉnh nhịp nhận đơn, GPS hay thông báo vì cần đối chiếu độ trễ và pin theo các kịch bản ở Đợt 3. Chưa thay cách tải video hoặc cắt phụ thuộc. Báo cáo release cho thấy thư viện native chiếm đa số dung lượng, nên cần chứng minh thư viện nào thật sự không dùng trước khi gỡ.

Trên máy thật, feed hiện chỉ có ít bài và video: PSS 214.780 KiB khi video đã tải, 222.339 KiB sau sáu lần vuốt, 223.139 KiB sau khi quay về trang chủ 8 giây. Mẫu này chưa đủ để kết luận rò rỉ bộ nhớ hay tác dụng của giới hạn ảnh trong màn soạn bài (lúc lấy mẫu vẫn là bản trước thay đổi đó). Bản profile mới đã được cài và mở trên RMX3261 sau sửa ảnh. Cần đo lại với tài khoản có feed dài và 6 ảnh được chọn trong màn soạn bài. Pin máy lúc đo là 22% và đang sạc, nên không dùng phiên này để suy ra mức tiêu hao pin.

## Tiến độ thực hiện (08/12/2026)

| Hạng mục | Thay đổi | Kiểm chứng |
| --- | --- | --- |
| Tín hiệu kết nối thực SSE & Poll dự phòng | Bổ sung `orderNotificationSseConnectedProvider` gắn trực tiếp vào vòng đời stream `OrderNotificationsRemoteDataSource.watch`; giãn poll đơn chờ của thợ lên 25s và chi tiết đơn lên 30s khi SSE thực sự kết nối, hạ ngay về 5s/12s khi mất kết nối. | Bài kiểm thử mới (`audit_optimizations_batch1_test.dart`) red → green; toàn bộ test `incoming_order_test`, `order_notifications_test`, `order_notification_coordinator_test` đạt. |
| Vòng đời Tab & Chat Room | Đổi `ChatInboxScreen` sang mở `/chat/room` qua root `GoRouter` và kiểm tra `TickerMode` trong `RouteVisibility` để chặn polling/SSE chạy ngầm khi đổi tab `IndexedStack`. | Bài kiểm thử `RouteVisibility` red → green. |
| Video Feed & Bộ nhớ đệm ảnh | `FeedAutoplayVideoPlayer` giải phóng decoder khi lỗi init, khi đổi tab (`TickerMode` tắt) hoặc ẩn nền, thay `ClipRRect` bằng `ClipRect`; đồng bộ cache key `_prefetch` với `FeedMediaGallery`; bỏ ép `memCacheHeight` và thêm `maxWidthDiskCache` ở `AppCachedImage`; giới hạn `imageCache` RAM 50 MiB / 250 ảnh ở `main.dart`. | 4 bài kiểm thử video/ảnh (`audit_optimizations_batch1_test.dart`) và toàn bộ `feed_widgets_test.dart` đạt. |
| Bản đồ, Danh sách & Upload Stream | Dùng singleton `TileProvider` (trần 40 MB thay cho 120 MB), đưa `ColorFiltered` vào `tileBuilder`, tách animation `_pulse` khỏi `MarkerLayer`, bọc `RepaintBoundary` cho `_LivePulseBadge`; ảo hóa `TransactionHistoryList` bằng `SliverList` khi >20 giao dịch; thay vòng lặp bỏ dấu 134 bước bằng `VietnameseSearchUtils`; stream ảnh chat qua `MultipartFile.fromFile`; sửa rò rỉ `PageController`, `ui.Image`, `distanceFilter: 10` iOS và khử lặp đăng ký FCM khi resume. | Bài kiểm thử `audit_optimizations_batch2_test.dart` red → green; các bộ test thu nhập, tracking, location, push đều đạt. |
| Bảo mật & Cấu hình Release Android | Chống race refresh token sau logout + thêm `sendTimeout: 30s`; khóa guard `/feed/compose` & `/edit` cho role không phải `PROVIDER`; lọc scheme/domain `url_launcher` (AI, MoMo, SePay, `tel:`); chặn dán số thập phân ở nạp ví; tắt `debugPrint` bản Release; thêm `network_security_config.xml`, rule ProGuard Tink và `localeFilters("vi", "en")`. | Bài kiểm thử `audit_security_batch3_test.dart` red → green; `dio_auth_refresh_test.dart` đạt; `flutter analyze --no-pub`: 0 lỗi. |

Đo kiểm bản `--profile` (`arm64`) trên Realme RMX3261 (`1531132810CA1NAL`, pin 34%, ADB reverse port 5000):
- **RAM PSS trước màn hình:** 180.495 KiB (~176,3 MiB, giảm ~18 MiB so với mốc profile 194 MiB trước đó); sau 6 lượt cuộn: 176.294 KiB (~172,2 MiB), không tăng tràn.
- **CPU trước màn hình (5 mẫu × 2s):** `0,0%`, `0,0%`, `51,8%` (nhịp linh vật), `3,7%`, `0,0%`.
- **CPU & RSS khi ẩn nền (3 mẫu × 2s):** `3,5%` → `0,0%`, `0,0%`; RSS giảm từ 264 MB xuống 47–50 MB.

