export interface HowItWorksStep {
  step: string;
  title: string;
  description: string;
  highlight: string;
}

export interface TrustPillar {
  title: string;
  subtitle: string;
  description: string;
  metric: string;
}

export interface ProviderBenefit {
  title: string;
  description: string;
}

export interface ProviderOnboardingStep {
  step: string;
  title: string;
  detail: string;
}

export interface FaqItem {
  id: string;
  group: 'customer' | 'provider';
  question: string;
  answer: string;
}

export const TRUST_STRIP_ITEMS = [
  '100% chuyên gia cá nhân kiểm duyệt KYC',
  'Bảng giá niêm yết đã thẩm định',
  'Thanh toán tiền mặt khi hài lòng',
  'Bảo vệ an toàn SOS & theo dõi GPS',
] as const;

export const HOW_IT_WORKS_STEPS: HowItWorksStep[] = [
  {
    step: '01',
    title: 'Chọn dịch vụ hoặc hỏi AI',
    description:
      'Khám phá danh mục dịch vụ tại nhà chuẩn hóa hoặc trò chuyện với Trợ lý AI Lambe để nhận gợi ý gói phù hợp nhu cầu và ngân sách.',
    highlight: 'Gợi ý thông minh theo giá thực tế',
  },
  {
    step: '02',
    title: 'Chọn chuyên gia gần bạn',
    description:
      'Xem danh sách chuyên gia cá nhân gần địa chỉ thực hiện kèm khoảng cách, lịch trống, đánh giá thực tế và mức giá niêm yết rõ ràng.',
    highlight: 'Minh bạch trước khi đặt lịch',
  },
  {
    step: '03',
    title: 'Theo dõi & trải nghiệm tại nhà',
    description:
      'Trao đổi trực tiếp qua chat trong ứng dụng, theo dõi lộ trình di chuyển theo thời gian thực và tận hưởng dịch vụ ngay tại không gian quen thuộc.',
    highlight: 'GPS Live + Chat gửi ảnh mẫu',
  },
  {
    step: '04',
    title: 'Nghiệm thu & trả tiền mặt',
    description:
      'Kiểm tra kết quả trước khi hoàn tất, thanh toán tiền mặt trực tiếp cho chuyên gia mà không cần đặt cọc trước. Đánh giá minh bạch sau mỗi đơn.',
    highlight: 'Không phí ẩn, không cọc trước',
  },
];

export const TRUST_VERIFICATION_PILLARS: TrustPillar[] = [
  {
    title: 'Định danh KYC nghiêm ngặt',
    subtitle: 'Xác thực cá nhân',
    description:
      'Mọi chuyên gia cá nhân trước khi kích hoạt đều phải hoàn tất xác minh số điện thoại OTP và hồ sơ định danh KYC dưới sự kiểm duyệt của đội ngũ Lambe.',
    metric: '100% KYC',
  },
  {
    title: 'Chứng chỉ & kinh nghiệm thực',
    subtitle: 'Chuẩn năng lực nghề',
    description:
      'Các dịch vụ chuyên môn cao như chăm sóc da, massage trị liệu hay tạo kiểu đều bắt buộc đối chiếu chứng chỉ hành nghề và số năm kinh nghiệm tối thiểu.',
    metric: 'Kiểm định tay nghề',
  },
  {
    title: 'Portfolio sản phẩm thật',
    subtitle: 'Hình ảnh minh chứng',
    description:
      'Hồ sơ chuyên gia hiển thị ảnh tác phẩm đã thực hiện và đánh giá đã xác thực từ các đơn hàng hoàn thành, giúp khách hàng yên tâm trước khi đặt lịch.',
    metric: 'Ảnh thực tế',
  },
  {
    title: 'Kiểm duyệt bảng giá công khai',
    subtitle: 'Chống báo giá mập mờ',
    description:
      'Mọi dịch vụ và thay đổi giá từ chuyên gia đều đi qua quy trình phê duyệt của Lambe. Dịch vụ phát sinh tại chỗ chỉ hợp lệ khi khách hàng xác nhận.',
    metric: 'Giá duyệt sẵn',
  },
];

export const PROVIDER_BENEFITS: ProviderBenefit[] = [
  {
    title: 'Tự do lịch làm & bán kính phục vụ',
    description:
      'Chủ động bật/tắt trạng thái nhận đơn, thiết lập khung giờ rảnh và khu vực di chuyển phù hợp ngay trên ứng dụng.',
  },
  {
    title: 'Tự xây dựng danh mục & giá đề xuất',
    description:
      'Đăng ký những dịch vụ thế mạnh của bạn với mức giá mong muốn trong khung duyệt minh bạch, không bị gò bó bởi mặt bằng cố định.',
  },
  {
    title: 'Tiếp cận khách hàng quanh khu vực',
    description:
      'Hệ thống điều phối theo vị trí giúp bạn nhận đơn từ khách hàng thực sự gần bạn, tối ưu thời gian di chuyển và tăng thu nhập đều đặn.',
  },
  {
    title: 'Ví đối tác & nạp tiền SePay QR tức thì',
    description:
      'Theo dõi số dư, lịch sử đối soát hoa hồng từng đơn hoàn thành và nạp ví nhanh chóng qua chuyển khoản mã QR SePay hoàn toàn minh bạch.',
  },
];

export const PROVIDER_ONBOARDING_STEPS: ProviderOnboardingStep[] = [
  {
    step: '1',
    title: 'Tải ứng dụng & xác minh SĐT',
    detail: 'Đăng nhập bằng số điện thoại, Google hoặc Facebook và hoàn tất xác thực OTP bảo mật.',
  },
  {
    step: '2',
    title: 'Gửi hồ sơ năng lực cá nhân',
    detail: 'Cung cấp giấy tờ KYC, chứng chỉ nghề (nếu dịch vụ yêu cầu), ảnh portfolio và danh mục giá đề xuất.',
  },
  {
    step: '3',
    title: 'Lambe thẩm định & mở nhận đơn',
    detail: 'Đội ngũ kiểm duyệt xét duyệt hồ sơ, kích hoạt tài khoản chuyên gia để bạn bắt đầu nhận lịch gần khu vực.',
  },
];

export const FAQ_ITEMS: FaqItem[] = [
  {
    id: 'faq-payment',
    group: 'customer',
    question: 'Khách hàng thanh toán dịch vụ bằng hình thức nào? Có phải cọc trước không?',
    answer:
      'Tại Lambe, khách hàng không cần chuyển khoản hay đặt cọc trước. Sau khi chuyên gia hoàn tất dịch vụ và bạn kiểm tra hài lòng, bạn thanh toán trực tiếp bằng tiền mặt đúng số tiền hiển thị trên đơn hàng.',
  },
  {
    id: 'faq-extra-fee',
    group: 'customer',
    question: 'Nếu phát sinh thêm dịch vụ trong lúc thực hiện thì tính giá thế nào?',
    answer:
      'Mọi dịch vụ phát sinh tại chỗ đều phải được chuyên gia gửi yêu cầu bổ sung trực tiếp trên ứng dụng với mức giá đã được Lambe duyệt trước, và chỉ được cộng vào hóa đơn khi bạn bấm xác nhận đồng ý.',
  },
  {
    id: 'faq-safety',
    group: 'customer',
    question: 'Lambe bảo vệ quyền riêng tư địa chỉ và an toàn tại nhà như thế nào?',
    answer:
      'Địa chỉ chi tiết của bạn được bảo vệ và chỉ mở cho chuyên gia đã nhận đơn. Trong suốt quá trình thực hiện, ứng dụng hỗ trợ theo dõi GPS, lưu bằng chứng trước/sau dịch vụ và tích hợp nút SOS kết nối ngay với bộ phận hỗ trợ an toàn của Lambe.',
  },
  {
    id: 'faq-rematch',
    group: 'customer',
    question: 'Nếu chuyên gia bận đột xuất hoặc từ chối yêu cầu đặt lịch thì sao?',
    answer:
      'Hệ thống Smart Rematch của Lambe sẽ tự động thông báo và gợi ý ghép nối nhanh với chuyên gia cá nhân gần nhất đáp ứng đúng dịch vụ và khung giờ bạn chọn, giảm tối đa thời gian chờ đợi.',
  },
  {
    id: 'faq-provider-join',
    group: 'provider',
    question: 'Tôi cần điều kiện gì để đăng ký trở thành Chuyên gia cá nhân trên Lambe?',
    answer:
      'Hiện tại Lambe tiếp nhận đối tác là cá nhân trực tiếp thực hiện dịch vụ làm đẹp tận nơi. Bạn chỉ cần tải ứng dụng, xác minh số điện thoại OTP, nộp hồ sơ KYC, hình ảnh portfolio thực tế và chứng chỉ nghề đối với các dịch vụ yêu cầu chuyên môn.',
  },
  {
    id: 'faq-provider-wallet',
    group: 'provider',
    question: 'Hoa hồng nền tảng và ví đối tác (SePay) hoạt động ra sao?',
    answer:
      'Vì khách hàng thanh toán tiền mặt trực tiếp cho bạn sau khi hoàn thành đơn, Lambe ghi nhận hoa hồng nền tảng bằng cách khấu trừ minh bạch từ ví đối tác trên ứng dụng. Bạn có thể kiểm tra từng giao dịch sổ cái và nạp ví tức thì qua chuyển khoản QR SePay.',
  },
];

export const LEGAL_DOCUMENTS = {
  privacy: {
    title: 'Chính sách bảo mật thông tin',
    updatedAt: 'Cập nhật lần cuối: 12/2026',
    intro:
      'Lambe cam kết bảo vệ dữ liệu cá nhân, địa chỉ thực hiện dịch vụ và quyền riêng tư của cả Khách hàng lẫn Chuyên gia cá nhân khi sử dụng nền tảng.',
    sections: [
      {
        heading: '1. Dữ liệu chúng tôi thu thập',
        body: 'Thông tin tài khoản xác thực qua Firebase (số điện thoại đã xác minh OTP, họ tên, ảnh đại diện), sổ địa chỉ nhận dịch vụ, lịch sử đơn hàng, hội thoại tư vấn và hồ sơ thẩm định năng lực đối với Chuyên gia cá nhân (KYC, chứng chỉ, portfolio).',
      },
      {
        heading: '2. Nguyên tắc bảo vệ địa chỉ khách hàng',
        body: 'Địa chỉ chi tiết nơi thực hiện dịch vụ không bao giờ hiển thị công khai. Chỉ chuyên gia đã chính thức tiếp nhận đơn hàng mới được cấp quyền xem địa chỉ phục vụ cho lịch hẹn đó.',
      },
      {
        heading: '3. Mục đích sử dụng & bảo mật dữ liệu',
        body: 'Dữ liệu chỉ phục vụ tìm kiếm chuyên gia gần vị trí, điều phối lịch hẹn, theo dõi an toàn đơn hàng (GPS/SOS), hỗ trợ giải quyết tranh chấp và gợi ý dịch vụ từ Trợ lý AI. Mọi phiên đăng nhập và truy cập tài nguyên đều được kiểm soát phân quyền nghiêm ngặt.',
      },
      {
        heading: '4. Quyền của người dùng',
        body: 'Bạn có quyền xem, cập nhật thông tin hồ sơ, quản lý danh sách địa chỉ đã lưu và gửi yêu cầu hỗ trợ về dữ liệu cá nhân qua kênh chăm sóc khách hàng của Lambe.',
      },
    ],
  },
  terms: {
    title: 'Điều khoản sử dụng nền tảng Lambe',
    updatedAt: 'Cập nhật lần cuối: 12/2026',
    intro:
      'Khi sử dụng website hoặc ứng dụng Lambe, bạn đồng ý với các nguyên tắc vận hành cốt lõi của nền tảng trung gian kết nối dịch vụ làm đẹp tận nơi.',
    sections: [
      {
        heading: '1. Vai trò trung gian của Lambe',
        body: 'Lambe là nền tảng công nghệ kết nối khách hàng có nhu cầu làm đẹp tại nhà với các Chuyên gia cá nhân đã được kiểm duyệt. Lambe không trực tiếp sở hữu salon và không trực tiếp thực hiện dịch vụ làm đẹp.',
      },
      {
        heading: '2. Minh bạch giá & thanh toán tiền mặt',
        body: 'Danh mục dịch vụ và mức giá hiển thị trên nền tảng đều được kiểm duyệt trước khi công khai. Khách hàng thanh toán tiền mặt trực tiếp cho chuyên gia sau khi dịch vụ hoàn tất. Các hạng mục phát sinh phải có xác nhận trên ứng dụng.',
      },
      {
        heading: '3. Trách nhiệm đối tác chuyên gia cá nhân',
        body: 'Chuyên gia cam kết cung cấp thông tin KYC và chứng chỉ trung thực, thực hiện đúng dịch vụ, đúng giờ hẹn, đảm bảo vệ sinh dụng cụ và duy trì số dư ví đối tác theo quy định hoa hồng nền tảng.',
      },
      {
        heading: '4. An toàn, hủy đơn và giải quyết tranh chấp',
        body: 'Mọi yêu cầu hủy đơn, phản hồi chất lượng hoặc sự cố an toàn (SOS) đều được ghi nhận kèm bằng chứng trên hệ thống để bộ phận vận hành Lambe tiếp nhận và xử lý công bằng cho các bên.',
      },
    ],
  },
} as const;
