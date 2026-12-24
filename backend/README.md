# Lambe Backend

Backend NestJS cho Lambe Beauty Booking. Người dùng xác thực qua Firebase bằng
số điện thoại, Google hoặc Facebook; backend kiểm tra Firebase ID token trước
khi cấp JWT riêng của Lambe. Mọi tài khoản Lambe vẫn phải có số điện thoại đã
xác minh.

Chat/AI cập nhật 30/10: mobile hỗ trợ gửi lại text/ảnh/thẻ dịch vụ bằng cùng
clientMessageId; AI có API kiểm tra lại card và giá trước thao tác, refresh
lịch sử theo batch, lọc dữ liệu trước Gemini và fallback khi nhà cung cấp lỗi.
Xem [AI API](docs/api/ai-consultation-api.md) và
[Chat contract](docs/api/customer-provider-chat-design.md). Cập nhật 13/11 thêm
migration và API đánh giá câu trả lời AI.

Hướng dẫn test bằng Docker/DB riêng, ma trận hai thiết bị và đánh giá Gemini
opt-in: [Kiểm chứng chat/AI](docs/quality/chat-ai-verification.md). Các số test ghi
trong tài liệu là kết quả của đợt 30/10, không phải kiểm tra được chạy lại
trong lần chỉ cập nhật tài liệu.

Backup/restore thử và cảnh báo API: [Hướng dẫn vận hành](docs/runbooks/operations-backup-monitoring.md).

## Stack

- NestJS 11
- Prisma 6
- PostgreSQL
- Redis cache
- JWT
- Firebase Authentication (Phone, Google, Facebook)

## Architecture

P6 bổ sung `infrastructure/observability`: middleware HTTP/SSE, metrics cục bộ,
API đọc tổng hợp và leaf `ObservabilityMetricsModule`. Push/Orders/Rematch/AI
import leaf module này; không phụ thuộc ngược vào dashboard hoặc internal
authentication chỉ để ghi counter. Request context ở `common/http/request-context.ts`.
DB vẫn giữ dữ liệu nghiệp vụ/hàng chờ, Redis giữ cache/vị trí/tín hiệu; không
thêm tracing backend hoặc kho time series. [Contract](docs/api/observability-api.md)
và [runbook](docs/quality/quality-operations-runbook.md) mô tả giới hạn hiện tại.

Lambe chỉ tiếp nhận hồ sơ và đơn mới cho đối tác cá nhân. Dữ liệu tổ chức cũ
được giữ để tra cứu đúng quyền trong [chat theo đơn](docs/api/organization-order-chat-api.md),
[tài chính và tiền thu hộ](docs/api/organization-finance-api.md) và
[đánh giá](docs/api/organization-member-reviews-api.md).

[Thông báo vận hành P5E.4](docs/api/provider-operational-notifications-api.md) tách
inbox owner khỏi thông báo đơn của worker. Có cảnh báo ví thấp, thành viên
khóa/nghỉ/tài khoản hạn chế và đối tác đình chỉ; push kiểm tra lại quyền trước
khi gửi. REST/SSE mới dùng User Access Token của chủ hồ sơ đối tác:

```text
GET   /api/me/provider/notifications?limit=20&cursor=<UUID>
GET   /api/me/provider/notifications/events?after=<SSE notice UUID>
GET   /api/me/provider/notifications/:id
PATCH /api/me/provider/notifications/:id/read
```

Push có thêm `notificationId` để dedupe. `PROVIDER_OWNER` mở notice rồi đọc
deepLink tài nguyên hiện tại; không nhầm với `PROVIDER` thực hiện đơn. SSE
owner có thứ tự sau commit; cần REST refresh cho readAt/resolvedAt. Chi tiết
envelope, lỗi quyền, reconnect và migration nằm trong tài liệu trên.

Backend sử dụng modular monolith: mỗi nghiệp vụ nằm trong một NestJS module và
không truy cập trực tiếp vào chi tiết nội bộ của module khác.

```text
src/
├── bootstrap/       # Thiết lập HTTP toàn cục
├── common/          # Thành phần dùng chung không thuộc nghiệp vụ cụ thể
├── config/          # Đọc và kiểm tra biến môi trường
├── infrastructure/  # PostgreSQL, Redis, Firebase, upload, email và audit
└── modules/         # Các module nghiệp vụ độc lập
```

Bên trong một module nghiệp vụ:

```text
application/  # Use case, điều phối transaction và dependency
domain/       # Quy tắc nghiệp vụ thuần, không phụ thuộc NestJS/Prisma khi có thể
controllers/  # HTTP transport
dto/          # Validation request/response boundary
guards/       # Authentication/authorization tại transport boundary
```

Controller không chứa nghiệp vụ. Application service không gọi controller.
Chi tiết PostgreSQL, Redis và Firebase chỉ đi qua các provider trong
`infrastructure`. Giao dịch thay đổi dữ liệu và audit log được ghi chung một
Prisma transaction. Redis làm cache-aside và giữ vị trí thời gian thực có TTL;
trạng thái đơn và dữ liệu giao dịch vẫn do PostgreSQL quyết định.

## Setup

```bash
npm install
```

Tạo file `.env` từ `.env.example`. `JWT_SECRET` và `INTERNAL_JWT_SECRET` phải là
hai giá trị ngẫu nhiên độc lập, mỗi giá trị dài ít nhất 32 ký tự.
`INTERNAL_JWT_SECRET` không được trùng với `JWT_SECRET` để token
người dùng và token nội bộ không thể dùng thay thế cho nhau. PostgreSQL local
mặc định được kết nối tại `localhost:55433`.

Đặt Firebase service account tại
`secrets/firebase-service-account.json`. Thư mục này đã bị loại khỏi Git và
Docker build context. Docker Compose chỉ mount file vào container ở chế độ đọc:

```env
FIREBASE_ENABLED="true"
FIREBASE_PROJECT_ID="lambe-f7213"
GOOGLE_APPLICATION_CREDENTIALS="/run/secrets/firebase-service-account.json"
```

Trên Render, vào **Environment → Environment Variables** và đặt:

```env
FIREBASE_ENABLED=true
FIREBASE_PROJECT_ID=lambe-f7213
```

Thêm `FIREBASE_SERVICE_ACCOUNT_JSON` với giá trị là toàn bộ nội dung JSON của
service account thuộc project `lambe-f7213`. Giữ nguyên các ký tự `\n` trong
`private_key` và lưu giá trị trực tiếp trên Render. Backend ưu tiên biến này
khi có giá trị. Chọn **Save only** trước khi deploy bản backend có hỗ trợ biến này.

Nếu sử dụng **Secret Files**, đường dẫn trên Render là
`GOOGLE_APPLICATION_CREDENTIALS=/etc/secrets/firebase-service-account.json`.

Nếu log `firebase.auth.unavailable` có `app/invalid-credential`, xem trường
`reason` để xử lý cấu hình trên Render:

- `file_not_found` hoặc `invalid_path` — đối chiếu biến môi trường với tên Secret File.
- `file_not_readable` — kiểm tra tài khoản chạy container có quyền đọc Secret File.
- `invalid_json`, `service_account_fields_missing` hoặc `invalid_key_format` — tải lại
  toàn bộ JSON của service account Firebase.
- `oauth_key_rejected` — kiểm tra khóa còn hoạt động và thuộc service account tương ứng.

Trên Firebase Console cần bật các provider Phone, Google và Facebook, cho phép
vùng SMS Việt Nam và cấu hình domain chạy frontend trong Authorized domains.
Với Facebook, nhập App ID/App Secret trong Firebase Console và thêm callback
`https://lambe-f7213.firebaseapp.com/__/auth/handler` vào Valid OAuth Redirect
URIs của ứng dụng trên Meta for Developers. Firebase Web SDK xử lý đăng nhập ở
client; private key của service account tuyệt đối không được đưa sang frontend.
SMS thật yêu cầu project liên kết Cloud Billing và chạy frontend trên domain
được Firebase cho phép. Khi phát triển local, ưu tiên Firebase Auth Emulator
hoặc số điện thoại kiểm thử đã cấu hình trong Firebase Console.

Đồng bộ database và generate Prisma Client:

```bash
npm run prisma:deploy
npm run prisma:generate
```

Chạy dev server:

```bash
npm run start:dev
```

API mặc định chạy tại:

```text
http://localhost:5000/api
```

## Docker Runtime

### Neon và Upstash

Để chạy chế độ cloud, đặt `DATABASE_URL` là URL pooled của Neon, `DIRECT_URL`
là URL direct của cùng database và `REDIS_URL` là URL TCP/TLS `rediss://` của
Upstash trong `backend/.env`. Bật `REDIS_ENABLED=true`. Chạy tại `backend`:

```powershell
docker compose -f docker-compose.yml -f docker-compose.cloud.yml up -d --wait
```

Trên Windows, có thể đặt `COMPOSE_FILE=docker-compose.yml;docker-compose.cloud.yml`
trong `.env` để dùng cùng cấu hình với các lệnh `docker compose` thông thường.
Cấu hình cloud lấy URL từ `.env` và chỉ chạy job `migrate` cùng API theo mặc định.
Kiểm tra `/api/health` có `services.database` và `services.cache` đều là `up`.
Job `migrate` chỉ áp dụng schema. Việc chuyển dữ liệu cần backup, restore và
đối chiếu riêng trước khi đổi kết nối.

### PostgreSQL và Redis local

`docker-compose.yml` chạy PostgreSQL 18 và Redis 7 cùng API. Dữ liệu được giữ trong
Docker volumes `lambe_postgres18_data` và `lambe_redis_data`; cổng host chỉ mở trên
`127.0.0.1:55433` và `127.0.0.1:56380`. Container kết nối qua DNS `postgres`
và `redis`, còn lệnh Prisma chạy trên host dùng URL `127.0.0.1` trong `.env`.
`docker compose down` không xóa volumes; không dùng `down -v` khi muốn giữ dữ liệu.

### Chuyển dữ liệu Neon sang Docker local

Trên máy có quyền chạy Docker CLI, tại thư mục `backend`:

```powershell
.\move-neon-to-local.ps1
```

Script giữ bản gốc `.env.neon-backup` (đã bị Git bỏ qua), dừng API và monitor
trong lúc sao chép, tạo archive `pg_dump` trong Docker volume `lambe_neon_export`,
khôi phục bằng `pg_restore` vào database local trống, kiểm tra Prisma migrations,
sau đó đổi URL trong `.env` và chạy lại stack. Neon không bị sửa hoặc xóa. Nếu
khôi phục lỗi, script giữ URL cloud và khởi động lại container API/monitor cũ;
database local có thể đã được khôi phục dở và cần kiểm tra trước khi thử lại.
Redis là cache/trạng thái ngắn hạn nên được tạo mới, không sao chép từ Upstash;
phiên đăng nhập và dữ liệu nghiệp vụ lưu trong PostgreSQL vẫn được chuyển.
Trong lúc API dừng, khách không thể tạo đơn mới; đảm bảo không có ứng dụng khác
ghi vào Neon trong khoảng sao chép để tránh bỏ sót thay đổi.

Sau khi chuyển, kiểm tra:

```powershell
docker compose ps
docker compose logs --tail=80 migrate lambe_server
npm run prisma:status
```

Health: `http://localhost:5000/api/health`. Monitor cảnh báo là tùy chọn:
`docker compose --profile monitoring up -d ops_monitor`. OSRM tùy chọn vẫn dùng
`docker compose --profile routing up -d`. File `docker-compose.test.yml` tạo
PostgreSQL/Redis tạm thời riêng cho test, không dùng volumes production local.

## Auth API

```text
POST /api/auth/firebase
POST /api/auth/firebase/phone-link-check
POST /api/auth/complete-registration
POST /api/auth/refresh
POST /api/auth/logout
GET  /api/auth/me
```

Mỗi HTTP response có header `x-request-id`. Client có thể gửi request ID hợp lệ
hoặc backend sẽ tự sinh UUID; giá trị này được lưu cùng audit log để truy vết.

Luồng hiện tại:

1. Người dùng chọn OTP, Google hoặc Facebook trên frontend.
2. Frontend nhận Firebase ID token rồi gửi tới `POST /api/auth/firebase`.
3. Backend dùng Firebase Admin SDK kiểm tra chữ ký, hạn token, trạng thái thu hồi
   và chỉ chấp nhận provider `phone`, `google.com` hoặc `facebook.com`.
4. Nếu token Google/Facebook chưa có số điện thoại, backend yêu cầu frontend liên
   kết và xác minh số qua Firebase Phone Authentication trước khi tiếp tục.
5. Nếu số đã có tài khoản, backend trả access token ngắn hạn và refresh token
   Lambe gắn với một phiên đăng nhập trong database.
6. Nếu là số mới, backend trả `registrationToken` có hạn 5 phút.
7. Frontend gửi `registrationToken` và `fullName` để hoàn tất đăng ký.
8. Gửi access token theo dạng `Authorization: Bearer <token>` để gọi `/auth/me`.
9. Khi access token hết hạn, gửi refresh token tới `POST /api/auth/refresh`.
   Mỗi lần refresh thành công sẽ thay thế refresh token cũ; tái sử dụng token cũ
   sẽ thu hồi phiên.
10. Gửi refresh token tới `POST /api/auth/logout` để thu hồi phiên hiện tại.

Access token mặc định có hạn 15 phút. Refresh token mặc định có hạn 30 ngày và
phải được mobile lưu bằng secure storage; không ghi token vào log hoặc analytics.

Backend không tạo hoặc lưu OTP. Hạn mức gửi, thời gian hiệu lực và chống lạm
dụng OTP thuộc trách nhiệm của Firebase; rate limit tại endpoint đổi token vẫn
được giữ như một lớp bảo vệ bổ sung.

Body hoàn tất đăng ký:

```json
{
  "registrationToken": "token nhận từ POST /api/auth/firebase",
  "fullName": "Nguyen Van A"
}
```

## Internal Admin Auth

Admin và bộ phận kiểm duyệt sử dụng hệ thống tài khoản nội bộ riêng, không đăng
nhập qua luồng Firebase của khách hàng.

```text
POST /api/admin/auth/login
POST /api/admin/auth/refresh
POST /api/admin/auth/logout
GET  /api/admin/auth/me
```

Tạo admin đầu tiên bằng lệnh sau. Mật khẩu không được đưa vào tham số command;
script chỉ đọc từ biến môi trường tạm thời `ADMIN_PASSWORD`.

```powershell
$env:ADMIN_PASSWORD="a-strong-passphrase-at-least-15-characters"
npm run admin:create -- --username admin --name "System Admin"
Remove-Item Env:ADMIN_PASSWORD
```

Đăng nhập:

```json
{
  "username": "admin",
  "password": "a-strong-passphrase-at-least-15-characters"
}
```

Access token nội bộ có thời hạn mặc định 15 phút. Refresh token được luân chuyển,
lưu hash trong database và gửi bằng cookie `HttpOnly`. Tài khoản bị khóa 15 phút
sau 5 lần nhập sai liên tiếp.

## Service Categories

Danh mục là nhóm dịch vụ cấp lớn dạng phẳng như `Tóc`, `Nail` hoặc `Makeup`.
Danh mục mới luôn được tạo ở trạng thái `INACTIVE`; admin phải kích hoạt trước
khi danh mục xuất hiện trong API công khai.

```text
GET   /api/categories
GET   /api/categories/:slug

GET   /api/admin/categories?page=1&limit=20&status=ACTIVE&search=toc
GET   /api/admin/categories/:id
POST  /api/admin/categories
PATCH /api/admin/categories/reorder
PATCH /api/admin/categories/:id/status
PATCH /api/admin/categories/:id
POST  /api/admin/categories/:id/cover-image
DELETE /api/admin/categories/:id/cover-image
```

Tất cả API dưới `/api/admin/categories` yêu cầu access token nội bộ có role
`ADMIN`. Role `MODERATOR` không được phép quản lý danh mục. Mã danh mục không
thể thay đổi sau khi tạo; việc lưu trữ dùng trạng thái `ARCHIVED`, không xóa cứng.
Mọi thao tác ghi đều được lưu vào audit log.

Body tạo danh mục:

```json
{
  "code": "HAIR",
  "name": "Tóc",
  "slug": "toc",
  "description": "Các dịch vụ chăm sóc và tạo kiểu tóc",
  "iconUrl": "content_cut",
  "sortOrder": 1
}
```

Body đổi trạng thái:

```json
{
  "status": "ACTIVE"
}
```

Các luồng trạng thái hợp lệ là `INACTIVE -> ACTIVE|ARCHIVED`,
`ACTIVE -> INACTIVE|ARCHIVED` và `ARCHIVED -> INACTIVE`.
`iconUrl` hiện chấp nhận mã Material Symbol hoặc URL HTTPS để tương thích với
bộ chọn icon của giao diện quản trị.
Ảnh bìa không nhận URL trong body tạo/cập nhật. Hãy tải file từ máy qua
`POST /api/admin/categories/:id/cover-image` để hệ thống kiểm tra nội dung file,
lưu Cloudinary và quản lý vòng đời ảnh.

## Media Upload

Swagger is available at `http://localhost:5000/docs` only in development.
The protected endpoint `POST /api/admin/upload/image` accepts JPEG, PNG, WEBP, and
GIF files up to 5 MB. It is available to `ADMIN` and `MODERATOR` accounts. For a
category cover, prefer `POST /api/admin/categories/:id/cover-image`; that endpoint
updates the category and removes a previously managed Cloudinary image.

Cloudinary is disabled until all required values are configured:

```env
CLOUDINARY_ENABLED="true"
CLOUDINARY_CLOUD_NAME="your-cloud-name"
CLOUDINARY_UPLOAD_PRESET="your-signed-upload-preset"
CLOUDINARY_KYC_UPLOAD_PRESET="your-signed-authenticated-preset"
CLOUDINARY_CHAT_UPLOAD_PRESET="your-signed-authenticated-chat-preset"
CLOUDINARY_PRIVATE_URL_TTL_SECONDS="300"
CLOUDINARY_API_KEY="your-api-key"
CLOUDINARY_API_SECRET="your-api-secret"
KYC_ENCRYPTION_KEY="base64-encoded-32-byte-key"
```

Do not commit the real API key or API secret. Upload folders are selected from a
server-controlled allowlist; arbitrary folder paths and SVG uploads are rejected.
Create the KYC preset as a signed preset and set its delivery type to
`authenticated`. Generate the encryption key once with
`node -e "console.log(require('crypto').randomBytes(32).toString('base64'))"`,
store it in the deployment secret manager, and keep backups: losing or rotating
this key without a migration makes existing identity numbers unreadable.

## Standard Services

Standard services are child records of a service category, for example
`Tóc -> Cắt tóc nam`. The platform owns these records; provider applications
reference them when declaring services and proposed prices.

```text
GET    /api/services?categorySlug=toc&targetAudience=MEN&search=cat&maxPriceAmount=300000
GET    /api/services/:slug

GET    /api/admin/services?page=1&limit=20&categoryId=:id&status=ACTIVE&search=toc
GET    /api/admin/services/:id
POST   /api/admin/services
PATCH  /api/admin/services/:id
PATCH  /api/admin/services/:id/status
PATCH  /api/admin/categories/:categoryId/services/reorder
POST   /api/admin/services/:id/cover-image
DELETE /api/admin/services/:id/cover-image
```

Create body example:

```json
{
  "categoryId": "6f0fb120-f590-4b63-8782-15ae57eeaba0",
  "code": "MEN_HAIRCUT",
  "name": "Cắt tóc nam",
  "slug": "cat-toc-nam",
  "description": "Cắt và tạo kiểu tóc nam tại nhà",
  "iconUrl": "content_cut",
  "minPriceAmount": 50000,
  "maxPriceAmount": 300000,
  "defaultDurationMinutes": 45,
  "targetAudience": "MEN",
  "sortOrder": 0
}
```

Prices are integer VND amounts. Both limits must be positive and
`minPriceAmount <= maxPriceAmount`. New services are `INACTIVE`, and they can
only be activated while their parent category is `ACTIVE`. Cover images must be
uploaded through the dedicated multipart endpoint rather than supplied as URLs.
`targetAudience` accepts `ALL`, `MEN`, or `WOMEN`. It is a recommendation signal;
it does not prevent a customer from viewing or booking another service.
`PATCH /api/admin/services/:id` accepts `categoryId` to move a service to
another category. The destination must exist and cannot be `ARCHIVED`; an
`ACTIVE` service requires an `ACTIVE` destination. The service name must remain
unique within the destination category.

## Customer Onboarding And Recommendations

Every newly registered customer receives a `CustomerProfile` with status
`NOT_STARTED`. All endpoints below require a user access token.

```text
GET  /api/onboarding/options
GET  /api/me/onboarding
PUT  /api/me/onboarding
POST /api/me/onboarding/complete
POST /api/me/onboarding/skip
GET  /api/me/recommendations/services?limit=20
```

The update endpoint is idempotent and accepts any subset of `gender`,
`preferredAudience`, `pricePreference`, `categoryIds`, `serviceIds`, and
`defaultAddress`. Completing onboarding requires at least one active category or
service interest. Skipping onboarding does not remove preferences and the user
may resume later.

Service recommendations prioritize explicit service interests, followed by
category interests and audience compatibility. `BUDGET` and `PREMIUM` price
preferences are used as tie breakers. Provider proximity is intentionally not
returned until provider service areas, online locations, and availability are
implemented.

## Provider Applications

Người đăng ký phải đăng nhập bằng access token người dùng. Một tài khoản chỉ có
một hồ sơ `DRAFT`, `PENDING_REVIEW` hoặc `NEEDS_CHANGES` tại cùng thời điểm.

```text
GET    /api/provider-applications/terms/current
GET    /api/provider-applications
GET    /api/provider-applications/:id
POST   /api/provider-applications
PATCH  /api/provider-applications/:id
POST   /api/provider-applications/:id/services
PATCH  /api/provider-applications/:id/services/:itemId
DELETE /api/provider-applications/:id/services/:itemId
POST   /api/provider-applications/:id/service-suggestions
PATCH  /api/provider-applications/:id/service-suggestions/:suggestionId
DELETE /api/provider-applications/:id/service-suggestions/:suggestionId
POST   /api/provider-applications/:id/documents/:type
GET    /api/provider-applications/:id/documents/:documentId/access
DELETE /api/provider-applications/:id/documents/:documentId
POST   /api/provider-applications/:id/terms/accept
POST   /api/provider-applications/:id/submit
POST   /api/provider-applications/:id/withdraw
```

Tài liệu hỗ trợ `PORTRAIT`, `ID_CARD_FRONT`, `ID_CARD_BACK`,
`IDENTITY_SELFIE`, `PROFESSIONAL_CERTIFICATE`, `BUSINESS_LICENSE`, `PORTFOLIO`
và `OTHER`. File phải là JPEG, PNG, WEBP hoặc GIF hợp lệ, tối đa 5 MB. Chứng chỉ
hoặc portfolio có thể gắn với dịch vụ bằng query `applicationServiceId`.

Nhân sự nội bộ dùng token nội bộ và quyền theo từng công việc để xét duyệt:

```text
GET   /api/admin/provider-applications
GET   /api/admin/provider-applications/:id
GET   /api/admin/provider-applications/:id/documents/:documentId/access
PATCH /api/admin/provider-applications/:id/checks/:section
PATCH /api/admin/provider-applications/:id/documents/:documentId/review
PATCH /api/admin/provider-applications/:id/services/:itemId/review
POST  /api/admin/provider-applications/:id/service-suggestions/:suggestionId/approve
POST  /api/admin/provider-applications/:id/service-suggestions/:suggestionId/reject
POST  /api/admin/provider-applications/:id/request-changes
POST  /api/admin/provider-applications/:id/reject
POST  /api/admin/provider-applications/:id/approve
```

Các nhóm kiểm tra là `IDENTITY`, `PORTRAIT`, `EXPERTISE`, `SERVICES` và `TERMS`.
Nếu dịch vụ chưa có, người đăng ký thêm đề xuất vào hồ sơ với `categoryId`,
`name`, `description`, `proposedPriceAmount` và `durationMinutes`. Hồ sơ có thể
được nộp chỉ với đề xuất dịch vụ. Admin duyệt bằng body của API tạo dịch vụ
(`categoryId`, `code`, `name`, `slug`, giá sàn/trần, đối tượng, thời lượng,
yêu cầu chứng chỉ/portfolio/kinh nghiệm). Backend tạo dịch vụ `ACTIVE` trong
catalog và mục dịch vụ `PENDING` cho đối tác trong cùng transaction. Giá đối
tác vẫn phải được duyệt riêng; hồ sơ không thể được duyệt cuối cùng khi còn
đề xuất `PENDING`. Nếu từ chối, Admin gửi `reason`; người đăng ký sửa hoặc xóa
đề xuất khi hồ sơ được trả về `NEEDS_CHANGES`.
Khi yêu cầu bổ sung, hạng mục `NEEDS_CHANGES` hoặc chưa xác minh (`PENDING`)
được chỉnh sửa; hạng mục `VERIFIED` vẫn khóa. Khi
duyệt, backend thực hiện một transaction để cấp role `PROVIDER`, tạo
`ProviderProfile`, ví VND số dư 0 và các `ProviderService` đã được xác minh.
CCCD, selfie và chứng chỉ chỉ xuất hiện trong API của chủ hồ sơ và API nội bộ,
không có trong API công khai cho khách hàng.

National ID values are encrypted with AES-256-GCM in PostgreSQL. An HMAC hash is
kept only for duplicate detection and exact internal search; normal responses
return a masked value. KYC images use Cloudinary `authenticated` delivery and
stored URLs are omitted from application responses. The two `access` endpoints
issue short-lived signed URLs, apply rate limits, and audit the viewer.

### Registration Upgrade

- `ADMIN`: toàn quyền, quản lý và giám sát; không phải bước duyệt bắt buộc.
- `MODERATOR` / `KYC_REVIEWER`: xem CCCD và tài liệu riêng tư, xác minh các nhóm,
  xét duyệt tài liệu/dịch vụ, yêu cầu bổ sung và trực tiếp duyệt/từ chối hồ sơ.
  Không cần chuyển hồ sơ sang Admin để ra quyết định cuối cùng.
- `SERVICE_REVIEWER`: chỉ xét duyệt `EXPERTISE`, `SERVICES` và giá dịch vụ đã đăng ký;
  không xem CCCD/tài liệu KYC và không duyệt/từ chối toàn bộ hồ sơ.
- `SUPPORT`: xem danh sách và thông tin tiến độ tối thiểu, không xem giấy tờ,
  ngày sinh hoặc CCCD. Vai trò mới không tự động cấp cho tài khoản hiện có.

Duyệt trực tiếp vẫn yêu cầu đủ các hạng mục đã xác minh và điều kiện dịch vụ/giá
hợp lệ. Audit log ghi người ra quyết định thực tế; cơ chế chống duyệt trùng và
gửi email kết quả vẫn áp dụng như trước.

Người đăng ký cá nhân phải đủ 18 tuổi (ngày tại Việt Nam). `birthDate` chỉ nhận
`YYYY-MM-DD`. Email trong hồ sơ là email liên hệ để Lambe gửi thông báo tiếp
nhận hồ sơ, yêu cầu bổ sung và kết quả xét duyệt; không dùng email OTP trong
luồng đăng ký đối tác.

API quản lý dịch vụ nhận thêm `requiresCertificate` (mặc định `false`),
`minPortfolioImages` (0-20, mặc định 0), `minExperienceYears` (0-80, mặc định 0).
Chứng chỉ/portfolio phải gắn đúng `applicationServiceId`. Khi duyệt, bằng chứng
phải `VERIFIED`. Cấu hình các yêu cầu này cho từng dịch vụ để áp dụng chính sách
chuyên môn; migration không tự áp đặt yêu cầu mới lên toàn bộ dịch vụ cũ.
`targetAudience` được trả kèm dịch vụ trong hồ sơ và không hạn chế giới tính thợ.

Nộp và duyệt đều kiểm tra lại dịch vụ/danh mục đang hoạt động, giá sàn/trần hiện
hành và điều kiện chuyên môn. Giao dịch khóa hồ sơ cha; nộp/duyệt còn khóa đọc
danh mục/dịch vụ để tránh thay đổi giá/trạng thái trong lúc xác minh. CCCD dùng
bảng `provider_identity_claims` để giữ quyền sở hữu định danh theo tài khoản:
cùng người được nộp hồ sơ mới với CCCD cũ, người khác không được dùng lại.
Giới hạn mỗi hồ sơ: 20 dịch vụ, 60 ảnh (tối đa 40 portfolio, 15 chứng chỉ, 5
tài liệu `OTHER`), mỗi ảnh vẫn tối đa 5 MB. Thay ảnh đơn không tăng số lượng.

Email tiếp nhận/duyệt/bổ sung/từ chối được ghi vào `mail_outbox` trong cùng
transaction với hồ sơ. Worker gửi mỗi 30 giây, thử lại tối đa 8 lần với khoảng
đợi tăng dần, tối đa 1 giờ. Sau khi gửi thành công, nội dung email được xóa khỏi
outbox. SMTP tắt thì email giữ trạng thái chờ. Mã email hết hạn không được gửi.
`failedAt` là dấu hiệu cần nhân sự vận hành xử lý. Cơ chế SMTP là at-least-once:
khi mất kết nối sau lúc gửi, email có thể bị gửi lặp; không cam kết exactly-once.

### Provider Setup

```text
GET /api/me/provider/setup
PUT /api/me/provider/setup
```

Chỉ tài khoản có `ProviderProfile` đã được duyệt mới sử dụng các API này.

```json
{
  "serviceAreaName": "Quận Cầu Giấy, Hà Nội",
  "serviceAreaLatitude": 21.0368,
  "serviceAreaLongitude": 105.7827,
  "serviceRadiusKm": 10,
  "workingHours": [{ "dayOfWeek": 1, "startMinute": 480, "endMinute": 1020 }],
  "enabledServiceIds": ["<ProviderService.id đã được duyệt>"]
}
```

Lịch theo giờ Việt Nam; 0 là Chủ nhật, 1-6 là Thứ hai-Thứ bảy. Bán kính 1-50 km,
tối đa 21 khung giờ không chồng lấn và ít nhất một dịch vụ đủ điều kiện. Không
được dùng thiết lập để bỏ đình chỉ hồ sơ/dịch vụ. Cấu hình hợp lệ chuyển hồ sơ
từ `SETUP_REQUIRED` sang `ACTIVE`, nhưng **không tự bật nhận đơn**.
`serviceAreaName` là nhãn hiển thị. Tọa độ tâm khu vực được dùng cho đơn đặt
lịch; bán kính được dùng cho cả đặt ngay và đặt lịch. Sau đó thợ phải chủ động
bật trạng thái online và gửi heartbeat vị trí. Với tìm kiếm đặt ngay, vị trí GPS
online trong Redis là tâm tính khoảng cách; API chỉ trả về thợ đúng dịch vụ và
nằm trong bán kính nhận đơn đã cấu hình.

Chưa bật tự động xóa KYC của hồ sơ cũ: cần chốt thời hạn lưu trữ, ngoại lệ khiếu
nại và quy trình xóa Cloudinary trước. Các thử nghiệm tự động dùng dữ liệu giả,
database kiểm thử riêng và mock email/upload, không gửi SMS/email thật.

Sau khi được duyệt, đối tác quản lý dịch vụ đang cung cấp và gửi đề xuất thêm/sửa
dịch vụ qua API; xem [quản lý dịch vụ đối tác](docs/api/provider-service-management-api.md).

## Customer Addresses And Provider Discovery

Khách hàng quản lý tối đa 10 địa chỉ. Mọi thao tác đều kiểm tra quyền sở hữu;
khi xóa địa chỉ mặc định, hệ thống tự chọn một địa chỉ còn lại làm mặc định.
Địa chỉ đầu tiên tự động là mặc định và không thể bỏ mặc định trực tiếp nếu chưa
chọn địa chỉ khác thay thế.

Mỗi địa chỉ hỗ trợ:

- `type`: `HOME`, `WORK` hoặc `OTHER`.
- `label` và `addressLine` để hiển thị.
- `provinceName`, `districtName`, `wardName`, `streetLine` để tách các cấp địa chỉ.
- `latitude`, `longitude` để tìm nhà cung cấp gần khách.
- `isMapConfirmed` để biết khách đã xác nhận ghim bản đồ.
- `contactName`, `contactPhone`, `note` và `isDefault`.

```text
GET    /api/me/addresses
POST   /api/me/addresses
PATCH  /api/me/addresses/:id
PUT    /api/me/addresses/:id/default
DELETE /api/me/addresses/:id
```

Ví dụ tạo địa chỉ từ vị trí hiện tại:

```json
{
  "type": "HOME",
  "label": "Nhà",
  "addressLine": "12 Nguyễn Huệ, Quận 1, TP.HCM",
  "provinceName": "Thành phố Hồ Chí Minh",
  "districtName": "Quận 1",
  "wardName": "Phường Bến Nghé",
  "streetLine": "12 Nguyễn Huệ",
  "latitude": 10.7731,
  "longitude": 106.703,
  "isMapConfirmed": true,
  "isDefault": true
}
```

Mobile phải tự xin quyền GPS, đọc tọa độ và reverse geocode bằng dịch vụ bản đồ;
backend không thể tự đọc vị trí thiết bị. Khi cập nhật vị trí, API yêu cầu gửi
đồng thời `latitude` và `longitude`. Nếu tọa độ đổi mà request không gửi
`isMapConfirmed`, backend tự đặt lại thành `false`.

Schema được triển khai bởi migration:

```text
20261003100000_expand_customer_addresses
```

Nhà cung cấp đã duyệt và hoàn tất setup có thể bật online khi có ít nhất một
khung giờ làm việc, một dịch vụ thực sự hoạt động và số dư ví khả dụng đạt mức
tối thiểu. `availableAmount = balanceAmount - heldAmount`; mức mặc định là
50.000 VND, cấu hình bằng `PROVIDER_MIN_RECEIVING_BALANCE`. Vị trí hiện tại chỉ
lưu trong Redis GEO, hết heartbeat mặc định sau 120 giây và không được trả công
khai cho khách hàng. PostgreSQL chỉ giữ phiên online để truy vết.

```text
GET  /api/me/provider/availability
POST /api/me/provider/availability/online
PUT  /api/me/provider/availability/heartbeat
POST /api/me/provider/availability/offline
```

Tìm kiếm dùng body để hạn chế tọa độ chính xác xuất hiện trong access log. Có thể
gửi `customerAddressId` hoặc cặp `latitude`/`longitude`; kết quả chỉ trả khoảng
cách đã làm tròn, hồ sơ công khai và dịch vụ phù hợp.

```text
POST /api/discovery/providers/search
GET  /api/providers/:id/public
```

```json
{
  "serviceId": "<Service.id>",
  "customerAddressId": "<CustomerAddress.id>",
  "radiusKm": 10,
  "limit": 20
}
```

`PROVIDER_LOCATION_TTL_SECONDS` cấu hình thời gian sống của heartbeat trong
khoảng 30-600 giây, mặc định 120 giây. Redis là thành phần bắt buộc đối với bật
online và tìm kiếm theo vị trí; các API dữ liệu PostgreSQL vẫn hoạt động nếu
Redis tạm thời không khả dụng.

Response trạng thái online có `receivingEligibility` gồm `eligible`,
`blockerCode`, `availableBalance` và `minimumBalance`. Nếu heartbeat phát hiện
hồ sơ, dịch vụ, lịch hoặc ví không còn hợp lệ, backend đóng phiên online và xóa
vị trí Redis. Discovery, tạo đơn và nhận đơn đều kiểm tra lại điều kiện
`availableAmount >= max(PROVIDER_MIN_RECEIVING_BALANCE, commissionAmount)`.

## Service Orders

Đơn hỗ trợ `ASAP` và `SCHEDULED`. Đặt ngay yêu cầu thợ đang online và dùng vị
trí Redis hiện tại làm tâm bán kính. Đặt lịch yêu cầu thời điểm cách hiện tại từ
60 phút đến 30 ngày, đồng thời kiểm tra tâm khu vực, bán kính riêng của thợ,
giờ làm việc, lịch giữ chỗ, lịch đã nhận và khoảng đệm di chuyển giữa hai khách.

```text
POST /api/orders/quote
POST /api/orders
GET  /api/me/orders
GET  /api/me/orders/:id
GET  /api/me/orders/:id/tracking
GET  /api/me/orders/:id/tracking/events
POST /api/me/orders/:id/cancel
POST /api/me/orders/:id/cancellation/decision
POST /api/me/orders/:id/review
POST /api/me/orders/:id/safety/sos
GET  /api/me/orders/:id/safety
POST /api/me/orders/:id/safety/evidence
GET  /api/me/orders/:id/safety/evidence/:evidenceId

GET  /api/me/provider/orders
GET  /api/me/provider/orders/:id
PUT  /api/me/provider/orders/:id/location
POST /api/me/provider/orders/:id/accept
POST /api/me/provider/orders/:id/reject
POST /api/me/provider/orders/:id/cancel
POST /api/me/provider/orders/:id/en-route
POST /api/me/provider/orders/:id/arrive
POST /api/me/provider/orders/:id/start
POST /api/me/provider/orders/:id/complete
POST /api/me/provider/orders/:id/evidence/:type
POST /api/me/provider/orders/:id/contact-attempt
POST /api/me/provider/orders/:id/cancellation-request
POST /api/me/provider/orders/:id/safety/sos
GET  /api/me/provider/orders/:id/safety
POST /api/me/provider/orders/:id/safety/evidence
GET  /api/me/provider/orders/:id/safety/evidence/:evidenceId

GET   /api/orders/:id/evidence/:evidenceId
GET   /api/me/notifications
PATCH /api/me/notifications/:id/read
GET   /api/providers/:id/reviews
GET   /api/providers/:providerId/members/:memberId/reviews

GET  /api/admin/orders/cancellation-requests
GET  /api/admin/orders/cancellation-requests/:id
GET  /api/admin/orders/cancellation-requests/:id/evidence/:evidenceId
POST /api/admin/orders/cancellation-requests/:id/decision

GET  /api/admin/safety/incidents
GET  /api/admin/safety/incidents/:id
GET  /api/admin/safety/incidents/:id/evidence/:evidenceId
POST /api/admin/safety/incidents/:id/close

GET    /api/providers/:id/availability
GET    /api/me/provider/calendar
POST   /api/me/provider/calendar/time-off
DELETE /api/me/provider/calendar/time-off/:id
```

`POST /api/orders` bắt buộc header `Idempotency-Key` (8-128 ký tự chữ/số/_/-).
Đơn có thể dùng địa chỉ đã lưu hoặc `inlineAddress` nhập riêng tại thời điểm đặt.
Retry cùng nội dung và key trả lại đơn cũ; đổi nội dung phải dùng key mới.
Quote và availability không giữ chỗ. Chỉ tạo đơn thành công mới giữ lịch tạm:
5 phút cho ASAP, tối đa 30 phút cho SCHEDULED. Một khách tối đa 3 yêu cầu chờ.

Khi nhận đơn, hệ thống khóa hồ sơ thợ, đơn và ví trong một transaction, kiểm tra số dư khả
dụng rồi tạo `HOLD`. Khách hủy đơn hợp lệ sẽ giải phóng khoản giữ. Thợ chỉ gọi
`complete` với body `{ "cashReceived": true }` sau khi đã thu đủ tiền mặt; khi
đó `HOLD` được chuyển thành giao dịch `COMMISSION`. Địa chỉ và số điện thoại
khách chỉ được trả cho thợ sau khi nhận đơn, không hiển thị với đơn bị từ chối,
hết hạn hoặc hủy.

Yêu cầu `PENDING_PROVIDER` quá `providerResponseDeadlineAt` được tác vụ bảo trì
chuyển sang `EXPIRED` mỗi phút và ghi `OrderStatusHistory`. API chỉ cho chuyển
tuần tự `ACCEPTED -> EN_ROUTE -> ARRIVED -> IN_PROGRESS -> COMPLETED`; thao tác
không còn hợp lệ trả `409 Conflict`.
Đến nơi dùng GPS hợp lệ, không bắt buộc chụp ảnh; bắt đầu/hoàn thành vẫn cần
ảnh riêng tư theo workflow. Sau khi đã
khởi hành, thợ gửi yêu cầu hủy để khách duyệt hoặc chuyển hỗ trợ; yêu cầu chưa
được quyết định vẫn giữ lịch và khoản HOLD. Thông báo lưu trong PostgreSQL,
có SSE và push outbox; nhận FCM trên thiết bị còn phụ thuộc cấu hình và quyền
thông báo. Khách đánh giá một lần sau khi hoàn thành.

Khách hoặc thợ có thể gửi SOS không cần ảnh khi đơn đang hoạt động. Backend đưa
đơn vào `SAFETY_HOLD`, giữ lịch/HOLD và chặn thợ nhận đơn khác cho tới khi
`ADMIN` hoặc `SUPPORT` đóng hồ sơ. Ảnh SOS lưu riêng tư và tách khỏi evidence
`INCIDENT` dùng cho yêu cầu hủy thông thường.

Schema được triển khai bởi migration:

```text
20261009100000_orders_and_wallet_holds
20261012120000_booking_calendar
20261012123000_booking_pending_index
20261013140000_order_workflow
20261013143000_order_contact_attempts
20261021180000_order_safety_incidents
```

PostgreSQL dùng exclusion constraint GiST ngăn các khoảng lịch active chồng nhau;
Redis chỉ cung cấp vị trí/heartbeat, không quyết định việc giữ lịch hay trừ ví.
Discovery lấy tối đa 300 ứng viên, lọc bán kính từng thợ và đọc lịch theo batch.
Đặt trước dùng PostgreSQL point GiST; đặt ngay dùng Redis GEO. Đây chưa phải
cam kết chịu tải production. Giờ di chuyển là ước lượng bảo thủ, chưa có routing
API/traffic. Một hồ sơ thợ hiện chỉ có năng lực phục vụ một đơn cùng lúc.

Contract, ví dụ request/response, giới hạn và cách chạy test PostgreSQL thật:
[Booking API](docs/api/booking-api.md). Swagger tương ứng tại `/docs`.
Tích hợp SOS, mobile/admin contract và giới hạn vận hành:
[Order Safety API](docs/api/order-safety-api.md).

## Provider Wallet and SePay Sandbox

The provider-wallet API is implemented for authenticated user accounts that
already own an approved provider profile and wallet. Every `/me/provider/wallet`
route requires `Authorization: Bearer <user_access_token>`.

```text
GET  /api/me/provider/wallet
GET  /api/me/provider/wallet/transactions
POST /api/me/provider/wallet/top-ups/sepay
GET  /api/me/provider/wallet/top-ups
GET  /api/me/provider/wallet/top-ups/:id


POST /api/payments/sepay/ipn
GET  /api/payments/sepay/checkout/:id
GET  /api/payments/sepay/success
GET  /api/payments/sepay/error
GET  /api/payments/sepay/cancel
```

Supported queries:

```text
GET /api/me/provider/wallet/transactions?type=TOP_UP&limit=20
GET /api/me/provider/wallet/top-ups?status=SUCCEEDED&limit=20
```

`limit` is optional and accepts `1..50` (default `20`). Transaction types are
`TOP_UP`, `HOLD`, `RELEASE`, `COMMISSION`, `ADJUSTMENT`, and `REFUND`. Top-up
statuses are `CREATED`, `PENDING_PAYMENT`, `SUCCEEDED`, `FAILED`, and `EXPIRED`.
The wallet summary exposes `balanceAmount`, `heldAmount`, and
`availableAmount = balanceAmount - heldAmount`; order eligibility must use the
available amount.

SePay is the active wallet top-up integration. Existing MoMo top-ups remain
available in wallet history for reconciliation. New SePay top-ups accept 1,000
through 50,000,000 VND. The wallet summary reports whether SePay top-ups are
available on the current deployment.

To expose the SePay sandbox routes with the repository's ngrok policy:

```powershell
ngrok http 5000 --traffic-policy-file .\ngrok-sepay-policy.yml
```

SePay uses the official `sepay-pg-node` SDK. Creating a SePay top-up returns a
Lambe `payUrl`; opening it submits the signed one-time payment form to SePay.
Only a paid IPN that passes authentication and matches the stored invoice,
amount, currency, captured order status and approved payment status can credit
the wallet. The success/error/cancel callbacks are navigation signals only.

```env
SEPAY_ENABLED="true"
SEPAY_ENVIRONMENT="sandbox"
SEPAY_MERCHANT_ID="..."
SEPAY_SECRET_KEY="..."
SEPAY_PUBLIC_BASE_URL="https://<ngrok-domain>"
SEPAY_IPN_URL="https://<ngrok-domain>/api/payments/sepay/ipn"
```

Configure the same `SEPAY_IPN_URL` in SePay Payment Gateway. The IPN endpoint
expects SePay's `X-Secret-Key` header and returns HTTP `200` after successful
processing. Migration: `20261009190000_sepay_wallet_top_ups`.

The SePay dashboard connectivity test sends a mock `PAYMENT_SUCCESS/CAPTURE`
payload without `X-Secret-Key`. Lambe accepts that specific request only inside
the automated test process (`NODE_ENV=test`), when both
`custom_data.test_mode` and `custom_data.webhook_test` are `true`, and the
invoice does not match any stored top-up. Every running backend requires the
configured secret for every IPN. This test path never mutates wallet data.

For local Docker development, expose port `5000` and use the generated HTTPS
domain as both `SEPAY_PUBLIC_BASE_URL` and the base of `SEPAY_IPN_URL`:

```powershell
ngrok http 5000
docker compose up -d --build lambe_server
```

Configure the dashboard IPN URL as:

```text
https://<ngrok-domain>/api/payments/sepay/ipn
```

The free ngrok domain may change after restarting the tunnel. When it changes,
update `.env`, update the SePay dashboard, then rebuild/restart the backend
container so the new values are loaded.

### SePay API flow

1. Call `POST /api/me/provider/wallet/top-ups/sepay` with a provider user access
   token and `{ "amount": 100000 }`.
2. Open the returned `payUrl`. Never expose merchant credentials to clients.
3. SePay sends the server-to-server IPN. Lambe settles the top-up atomically and
   idempotently.
4. Query `GET /api/me/provider/wallet/top-ups/:id` after checkout navigation.
   Treat only `SUCCEEDED` as paid.

Supported top-up statuses are `CREATED`, `PENDING_PAYMENT`, `SUCCEEDED`,
`FAILED`, and `EXPIRED`. A redirect to the success URL is not payment proof.

Troubleshooting:

- `404` from ngrok: verify the tunnel targets host port `5000` and the URL ends
  with `/api/payments/sepay/ipn`.
- `400`: the dashboard payload does not match the accepted SePay schema.
- `401`: a real IPN, or any production IPN, is missing or has an invalid `X-Secret-Key`.
- `404` for a real invoice: `invoice_no` does not match a stored top-up.
- `409`: amount, currency, or payment state does not match the pending top-up.
- A dashboard test returning `200` never means money was added. Verify a real
  sandbox payment through the top-up status and wallet transaction.

## Internal account operations

Hợp đồng API, ma trận role, quy tắc redaction và bằng chứng kiểm thử chi tiết:
[`docs/api/operations-api.md`](docs/api/operations-api.md).

After the database migration, an existing admin can manage staff using an
internal Bearer access token. `MAIL_ENABLED=true` and working SMTP are required
to invite staff or send a password setup/reset email. The API never returns a
setup token; the recipient receives a one-time token by email. An admin can
bootstrap the first account with `npm run admin:create`.

| Method | Path                                              | Purpose                                                                             |
| ------ | ------------------------------------------------- | ----------------------------------------------------------------------------------- |
| GET    | `/api/admin/internal-accounts`                    | Filtered, paginated account list                                                    |
| GET    | `/api/admin/internal-accounts/:id`                | Account detail                                                                      |
| POST   | `/api/admin/internal-accounts`                    | Invite staff; body `username`, `fullName`, `email`, `roles[]`                       |
| PATCH  | `/api/admin/internal-accounts/:id`                | Update name/email                                                                   |
| PUT    | `/api/admin/internal-accounts/:id/roles`          | Replace roles; body `roles[]`                                                       |
| POST   | `/api/admin/internal-accounts/:id/disable`        | Disable and revoke sessions                                                         |
| POST   | `/api/admin/internal-accounts/:id/enable`         | Re-enable a disabled account                                                        |
| POST   | `/api/admin/internal-accounts/:id/password-reset` | Email a new setup token                                                             |
| POST   | `/api/admin/auth/activate`                        | Set password with emailed `token` and `password`                                    |
| POST   | `/api/admin/auth/change-password`                 | Change own password with `currentPassword`, `newPassword`; all sessions are revoked |
| GET    | `/api/admin/audit-logs`                           | Filtered, paginated redacted audit log                                              |
| GET    | `/api/admin/audit-logs/:id`                       | Redacted audit record                                                               |

Only `ADMIN` can use internal-account and audit endpoints. Setup tokens expire
after 24 hours for an invitation and 1 hour for a password reset. Disabling an
account or changing its email invalidates outstanding setup tokens. The last
active admin cannot lose the `ADMIN` role or be disabled. The audit read API
never returns free-form metadata, IP addresses, or user-agent strings.

## Order operations

`ADMIN`, `SUPPORT`, and `MODERATOR` can call `GET /api/admin/orders` with
optional `status`, `bookingType`, `customerId`, `providerId`, `from`, `to`,
`page`, and `limit`. `GET /api/admin/orders/:id` returns an order detail with a
chronological `timeline` assembled from status changes, evidence captures, and
cancellation requests. Lists never include contact details or exact addresses.
Only `ADMIN` receives contact details, exact address coordinates, and commission
fields in the detail response; those reads are audited. Support and moderator
responses omit them. `GET /api/admin/orders/:id/evidence/:evidenceId` is
admin-only and returns a short-lived signed URL for private evidence after an
audit entry is written. No public Cloudinary identifier is returned.

## Beauty Feed retirement

Migration `20261214000000_retire_feed_cache_triggers` stops shared tables
from adding Feed cache events. Migration `20261214143000_retire_feed_data`
removes the Feed tables, types and columns. Apply the data migration after
the backend stops serving Feed endpoints and the Feed media inventory has
been cleared. Prisma retains the earlier migrations in its history.

## Scripts

```bash
npm run build
npm run lint
npm run lint:fix
npm run typecheck
npm run typecheck:test
npm run check
npm run check:all
npm test
npm run test:e2e
npm run prisma:generate
npm run prisma:migrate
npm run prisma:deploy
npm run prisma:status
npm run prisma:studio
npm run admin:create -- --username admin --name "System Admin"
```

## Quality and operations — P6 (2026-10-31)

Quality/operations P6 adds ADMIN-only `GET /api/admin/observability`, bounded
HTTP/SSE/queue metrics, worker health and Redis reconnect recovery. The full
response contract, field units, errors and frontend rules are in
[Observability API](docs/api/observability-api.md). See the
[operations runbook](docs/quality/quality-operations-runbook.md),
[verification report](docs/quality/quality-verification-2026-10-30.md),
[security evidence](docs/quality/quality-security-evidence.md),
[performance baseline](docs/quality/quality-performance-baseline.md), and
[OpenAPI compatibility checks](docs/quality/quality-openapi-compatibility.md).
P5 development remains paused. These checks do not move payment gateways out
of sandbox or add payouts.

The P6 deployed snapshot had 313 HTTP operations / 101 schemas. P6 closed
27 of 39 QA items; the remaining work is explicitly retained in the plan.
Use the UI/operations documentation for the proposed Admin screen: the new
backend endpoint does not mean that screen has been built.

## Notes

- Prisma schema chính nằm ở `prisma/schema.prisma`.
- Migration chính nằm ở `prisma/migrations`.
- Không dùng schema/migration trong `src/database/prisma` nữa.
- Redis là cache tùy chọn khi chạy local và được bật mặc định trong Docker.
- Firebase Auth Emulator có thể dùng trong development/test mà không gửi SMS thật.
- Production bắt buộc cấu hình CORS bằng các HTTPS origin cụ thể, Firebase project
  và service account; không được bật Firebase Auth Emulator.
- Refresh token quản trị mới gắn với session bằng chữ ký. Dùng lại token đã xoay
  sẽ thu hồi session và ghi audit. Token cũ tạo trước bản nâng cấp vẫn dùng được
  đến lần refresh tiếp theo nhưng chưa phát hiện được replay.
- Khi Redis được bật, global rate limiting dùng Redis storage dùng chung.
  Redis hỏng thì các route được bảo vệ fail-closed 503; không tự rơi về bộ nhớ
  để bỏ qua giới hạn. Chỉ khi Redis bị vô hiệu hóa trong development/test mới
  dùng memory storage mỗi tiến trình. Production yêu cầu Redis. Health được
  miễn riêng hai cửa sổ throttle để vẫn báo được tình trạng dependency.
