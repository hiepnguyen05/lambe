import { normalizeName } from '../../../common/utils/text-normalizer';

const BOOKING_GUIDANCE =
  'Bạn có thể đặt lịch ngay trong Lambe. Chọn dịch vụ, địa chỉ và khung giờ, rồi xem chuyên viên và báo giá trước khi xác nhận.';

function asksHowToBook(text: string): boolean {
  return (
    asksToStartBooking(text) ||
    (/\b(?:dat lich|dat hen|dat dich vu|book lich)\b/u.test(text) &&
      /\b(?:cach|huong dan|lam sao|the nao|kieu gi|o dau|sai khong|duoc khong|on khong)\b/u.test(
        text,
      ) &&
      !/\b(?:dich vu nao|nen dat lich nao)\b/u.test(text))
  );
}

export function asksToStartBooking(text: string): boolean {
  return /^(?:(?:the |vay )?dat(?: lich)? (?:kieu gi|the nao|nhu the nao|ra sao|lam sao)|(?:lam sao de dat|cach dat)(?: lich)?)(?: vay| a)?[.!?,… ]*$/u.test(
    normalizeName(text),
  );
}

export function asksToFindOfferedProvider(text: string): boolean {
  return /^(?:tim|kiem) (?:cho|giup) (?:toi|minh|em|chi)(?: voi| nhe| di)?[.!?,… ]*$/u.test(
    normalizeName(text),
  );
}

export function acknowledgeAdvice(
  text: string,
  previousQuestion?: string,
): string | null {
  const current = normalizeName(text).replace(/[.!?,…]+$/u, '').trim();
  if (/^(?:tot|hay lam|cam on(?: ban| nhieu)?)$/u.test(current))
    return 'Nếu cần tư vấn thêm, bạn cứ nói mình nhé.';
  if (/^(?:a )?(?:the a|vay a|ra vay|hieu roi)$/u.test(current))
    return 'Đúng rồi bạn.';
  if (!/^(?:ok(?:ay)?|duoc(?: nhe| nha)?|dc|u|um|uh|uhm)$/u.test(current))
    return null;
  if (!previousQuestion) return 'Ừ, bạn cứ nói mình nếu cần thêm nhé.';
  const question = normalizeName(previousQuestion);
  if (/\bhay\b/u.test(question) && !/\bhay khong\b/u.test(question))
    return 'Bạn thích phương án nào trong hai lựa chọn đó hơn?';
  return null;
}

export function replyToConversationCue(
  text: string,
  previousUserText?: string,
): string | null {
  const current = normalizeName(text)
    .replace(/[.!?,…]+$/u, '')
    .trim();
  if (/^(?:cam on(?: ban| nhieu)?|thanks|thank you)$/u.test(current))
    return 'Không có gì nhé.';
  if (
    /^(?:e[, ]+)?(?:nghe (?:toi|minh) noi|(?:ban )?khong nghe (?:toi|minh) noi(?: a)?|(?:toi|minh) co y dinh (?:the nay|nhu nay)|doi (?:toi|minh) noi het)(?: voi| nhe)?$/u.test(
      current,
    )
  ) {
    return 'Mình nghe đây, bạn cứ nói tiếp.';
  }
  if (
    /^(?:tu van (?:kieu )?gi(?: the| vay)?|(?:ban )?hieu sai y (?:toi|minh)(?: roi)?|khong phai y (?:toi|minh)(?: roi)?)$/u.test(
      current,
    )
  ) {
    const previous = previousUserText ? normalizeName(previousUserText) : '';
    return `Mình hiểu chưa đúng ý bạn. ${
      asksHowToBook(previous)
        ? BOOKING_GUIDANCE
        : 'Bạn muốn mình trả lời phần nào trước?'
    }`;
  }
  if (asksHowToBook(current)) return BOOKING_GUIDANCE;
  if (
    previousUserText &&
    /^(?:nhung |the )?(?:(?:toi|minh) )?lam vay co sai khong$/u.test(current)
  ) {
    return 'Bạn đang hỏi về việc đặt lịch trong Lambe hay về chuyện bạn vừa kể?';
  }
  return null;
}

export function asksForServiceOptions(text: string): boolean {
  const request = normalizeName(text);
  return /\b(?:(?:goi y|cho xem|xem lai|chon|so sanh|co) (?:giup (?:toi|minh) )?(?:loai )?dich vu|dich vu nao|phuong an (?:khac|re hon)|loai nao (?:khac|re hon)|re hon)\b/u.test(
    request,
  );
}

export function asksForCatalogOverview(
  text: string,
  hasCurrentTopic = false,
): boolean {
  const request = normalizeName(text).replace(/[.!?,…]+$/u, '').trim();
  if (
    hasCurrentTopic &&
    !/\b(?:nhung dich vu|cac dich vu|danh sach|danh muc|tat ca)\b/u.test(request)
  ) return false;
  return /^(?:(?:hien (?:tai|gio) )?(?:(?:ben (?:lambe|minh|ban|nay|day)|lambe|app) )?(?:hien (?:tai|gio) )?co (?:nhung |cac |tat ca )?(?:danh muc |loai )?dich vu (?:gi|nao)(?: vay| the| a| khong)?|(?:cho (?:minh|toi) )?xem (?:danh sach|danh muc|tat ca) dich vu)$/u.test(
    request,
  );
}

export function asksAboutServiceAvailability(text: string): boolean {
  const request = normalizeName(text);
  return (
    !/\b(?:lam duoc the|nhu the|nhu vay|the nay|the do)\b/u.test(request) &&
    /(?:\b(?:ben (?:lambe|minh|ban|nay|day)|lambe|app) (?:hien tai |hien gio )?co\b|^co (?:dich vu|lam|nhan lam|cung cap)\b).+\b(?:khong|ko)(?: a| vay| the)?[.!?,… ]*$/u.test(
      request,
    )
  );
}

export function asksForAdviceOnly(text: string): boolean {
  return /\b(?:(?:tu van|goi y) (?:kieu toc|toc|mau nail|tone|tong mau)|co nen|co so|lieu co|co bi|duoc khong|co lau khong|bao lau|cach (?:tu lam|giu nep|cham soc|dam lai)|co sexy|the nao de)\b/u.test(
    normalizeName(text),
  );
}

export function nailDesignAdvice(text: string): string | null {
  const request = normalizeName(text);
  if (
    asksForAdviceOnly(text) ||
    /\bkhong (?:muon |thich |can )?(?:lam |ve |qua )?(?:nail |mong )?(?:nghe thuat|hoa tiet|van da)\b/u.test(request) ||
    !/\b(?:nghe thuat|hoa tiet|van da|la vang|mau loang)\b/u.test(request)
  ) return null;
  return 'Nếu thích bộ móng có điểm nhấn, bạn có thể chọn nền nude và vẽ vân đá trên một hoặc hai móng. Các móng còn lại giữ màu trơn để tổng thể vẫn nhẹ nhàng.';
}

export function asksOnlyAboutOccasion(text: string): boolean {
  return /^(?:(?:sap|gan|den|toi) tet(?: roi| nua roi)?|tet (?:sap toi|den roi|roi))[.!?,… ]*$/u.test(
    normalizeName(text),
  );
}

export function partyMakeupAdvice(
  text: string,
  recentUserTexts: string[],
): string | null {
  const latest = normalizeName(text);
  const turns = [latest, ...recentUserTexts.map(normalizeName)];
  const occasion = turns.some((turn) =>
    /\b(?:dam cuoi|an cuoi|du tiec|di tiec|tiec toi|du gala|di su kien|ra mat gia dinh)\b/u.test(
      turn,
    ),
  );
  if (
    !occasion ||
    turns.some((turn) =>
      /\b(?:la co dau|lam co dau|dam cuoi cua (?:toi|minh|em))\b/u.test(turn),
    )
  ) return null;

  const boldLook = /\b(?:noi bat|ruc ro|sac sao|an tuong|dep hon co dau)\b/u;
  if (
    /\bkhong (?:muon |can |thich )?(?:qua |that )?(?:noi bat|ruc ro|sac sao|an tuong)\b/u.test(latest) ||
    !boldLook.test(latest) ||
    !(/\b(?:muon|thich|chon|uu tien)\b/u.test(latest) ||
      /^(?:that |kieu |phong cach )?(?:noi bat|ruc ro|sac sao|an tuong)\b/u.test(latest))
  ) return null;

  return 'Để nổi bật khi dự tiệc, bạn có thể thử tông đồng ánh nhũ nhẹ ở mắt, eyeliner mảnh và son đỏ gạch. Nền mỏng sẽ giúp tổng thể vẫn thanh lịch.';
}

export function expressesServiceIntent(text: string): boolean {
  const request = normalizeName(text);
  if (
    /\b(?:co nen|nen lam gi|nen .* khong|the nao|kieu nao|co .* khong|mat bao lau)\b/u.test(
      request,
    )
  ) {
    return false;
  }
  return /(?:^|\b(?:muon|can|dinh) (?:duoc )?)(?:lam (?:lai )?(?:bo )?(?:toc|mong|nail|vuot)|(?:lam )?(?:cat|uon|nhuom|tao kieu|son gel|thao gel|trang diem|makeup|massage|goi dau|cham soc da|nail|mong|noi mi|uon mi))\b/u.test(
    request,
  );
}

export function withoutBookingPrompt(reply: string): string {
  return reply
    .split(/(?<=[.!?])\s+|\n/u)
    .filter(
      (sentence) =>
        !/\b(?:(?:bam|nhan|an|cham) (?:vao )?(?:nut|the)|(?:moi ban|ban hay|ban co the|minh co the) (?:xem ho so|dat lich|tim (?:giup )?(?:vai )?(?:tho|chuyen vien)))\b/u.test(
          normalizeName(sentence),
        ),
    )
    .join(' ')
    .trim();
}

export function isBookingQuestion(text: string): boolean {
  return /\b(?:(?:tim|kiem|xem|chon|goi|ket noi|gioi thieu) (?:giup )?(?:[a-z]+ ){0,3}(?:tho|chuyen vien|salon)|dat (?:lich|hen|dich vu)|(?:quan|phuong|khu vuc|dia chi|vi tri) (?:nao|o dau)|o dau de (?:minh |ban )?tim)\b/u.test(
    normalizeName(text),
  );
}

export function asksAboutDuration(text: string): boolean {
  return /\b(?:bao lau|mat may phut|mat bao nhieu phut|co lau khong|thoi luong|mat bao nhieu thoi gian)\b/u.test(
    normalizeName(text),
  );
}

export function readMakeupRepair(text: string, recentUserTexts: string[]) {
  const normalize = (value: string) =>
    normalizeName(value).replace(/\b(?:ko|khg|k)\b/gu, 'khong');
  const latest = normalize(text);
  const turns = [latest, ...recentUserTexts.map(normalize)];
  const makeup = /\b(?:trang diem|makeup|make up|lop make|lop nen)\b/u;
  const damage = /\b(?:lem|nhoe|troi|bay het|hong|xit nuoc|do nuoc|bi uot)\b/u;
  if (!turns.some((turn) => makeup.test(turn) && damage.test(turn)))
    return null;

  const noSupplies =
    /\bkhong (?:mang|co|dem|cam)(?: theo)? (?:san )?(?:do|my pham|phan|kem nen|son)\b/u;
  const shortRequest =
    /^(?:(?:goi y|chi) (?:minh |toi )?cach(?: di| voi| xu ly)?|cach nao|lam sao(?: day| gio)?|gio sao|dot|tu van kieu gi(?: the| vay)?)[.!? ]*$/u;
  const urgent =
    /\b(?:gap|cuu|ngay bay gio|phai ra ngoai ngay|sap den gio|khong kip)\b/u;
  const handlesThisTurn =
    (makeup.test(latest) &&
      (damage.test(latest) ||
        /\b(?:lay lai|cuu|sua|dam lai|lam lai|xu ly)\b/u.test(latest))) ||
    noSupplies.test(latest) ||
    shortRequest.test(latest) ||
    /\b(?:xu ly|ra ngoai|den cuu|chuyen vien|tho)\b/u.test(latest);
  if (!handlesThisTurn) return null;

  const lacksSupplies = turns.some((turn) => noSupplies.test(turn));
  const firstStep =
    'Bạn dùng khăn giấy sạch thấm nhẹ vùng bị ướt, rồi gấp khăn lại để lấy bớt phần lem ở viền. Chờ da khô, tránh chà mạnh.';
  return {
    reply: lacksSupplies
      ? `${firstStep} Không có đồ trang điểm thì chưa thể dặm lại lớp nền đã trôi, nhưng bạn có thể làm gọn phần lem ngay.`
      : `${firstStep} Nếu có mang đồ theo, bạn dặm một lớp mỏng đúng phần đã trôi.`,
    needsHelpSoon: lacksSupplies || turns.some((turn) => urgent.test(turn)),
  };
}

const FALLBACK_QUESTIONS: Partial<Record<string, string>> = {
  hair: 'Bạn muốn chỉnh kiểu tóc hiện tại hay muốn cắt hoặc làm lại?',
  makeup: 'Bạn muốn sửa lớp makeup hiện tại hay chọn kiểu trang điểm từ đầu?',
  nail: 'Bạn muốn xử lý bộ móng hiện tại hay làm một bộ mới?',
  massage: 'Bạn muốn thư giãn toàn thân hay tập trung vào một vùng cụ thể?',
  skin: 'Bạn muốn chọn bước chăm sóc cơ bản hay đang cần xử lý một vấn đề của da?',
};

export function consultationFallbackQuestion(domains: string[]): string | null {
  return domains.length === 1 ? (FALLBACK_QUESTIONS[domains[0]] ?? null) : null;
}

/** Keep one follow-up outside the advice so clients do not render it twice. */
export function normalizeConsultationText(
  reply: string,
  followUp?: string | null,
) {
  const sentences = reply.match(/[^.!?]+[.!?]*/gu) ?? [reply];
  const questions = sentences.filter((sentence) => sentence.includes('?'));
  const candidate = followUp?.trim() || questions[0]?.trim() || null;
  const followUpQuestion = candidate
    ? (candidate.includes('?')
        ? `${candidate.split('?')[0].trim()}?`
        : candidate
      ).slice(0, 300)
    : null;
  const advice = sentences
    .filter((sentence) => !sentence.includes('?'))
    .join('')
    .trim();
  return {
    reply: advice || 'Mình cần thêm một chút thông tin để tư vấn phù hợp hơn.',
    followUpQuestion,
  };
}

export interface ConsultationOutcomeInput {
  intent: 'CONSULTATION' | 'PROVIDER_SEARCH' | 'PRICE_INQUIRY' | 'OUT_OF_SCOPE';
  wantsProvider: boolean;
  needsLocation: boolean;
  needsBookingTime: boolean;
  discoveryDegraded: boolean;
  safeReply: string;
  safeFollowUp: string | null;
  bookingInvitation?: string;
  services: Array<{
    id: string;
    name: string;
    minPriceAmount: number;
    maxPriceAmount: number;
  }>;
  providersCount: number;
  requiresServiceSelection?: boolean;
  paused?: boolean;
  allowServiceNudge?: boolean;
  lookingForMakeupRedo?: boolean;
}

export function buildConsultationOutcome(input: ConsultationOutcomeInput) {
  const service = input.services[0];
  const reply = resolveConsultationReply(input, service);
  const conversionPrompt =
    !input.paused &&
    input.intent === 'CONSULTATION' &&
    input.allowServiceNudge &&
    input.safeReply &&
    service &&
    !input.safeFollowUp
      ? (input.bookingInvitation ??
        (input.services.length > 1
          ? 'Bạn có thể chọn phương án ưng ý để xem chuyên viên phù hợp.'
          : `Bạn muốn xem chuyên viên và giá thực tế cho ${service.name} không?`))
      : null;

  const nextActions: Array<{
    type:
      | 'VIEW_SERVICE'
      | 'SELECT_ADDRESS'
      | 'SELECT_BOOKING_TIME'
      | 'FIND_PROVIDER'
      | 'CREATE_QUOTE';
    label: string;
    targetId?: string;
  }> = input.services.map((item) => ({
    type: 'VIEW_SERVICE',
    label: 'Xem dịch vụ',
    targetId: item.id,
  }));

  if (input.wantsProvider && service) {
    if (input.requiresServiceSelection) {
      for (const item of input.services)
        nextActions.push({
          type: 'FIND_PROVIDER',
          label: 'Tìm chuyên viên',
          targetId: item.id,
        });
    } else if (input.needsLocation) {
      nextActions.push({ type: 'SELECT_ADDRESS', label: 'Chọn địa chỉ' });
    } else if (input.needsBookingTime) {
      nextActions.push({
        type: 'SELECT_BOOKING_TIME',
        label: 'Chọn thời gian',
      });
    } else if (input.providersCount > 0) {
      nextActions.push(
        {
          type: 'FIND_PROVIDER',
          label: 'Xem chuyên viên',
          targetId: service.id,
        },
        { type: 'CREATE_QUOTE', label: 'Xem báo giá' },
      );
    } else {
      nextActions.push({
        type: 'SELECT_BOOKING_TIME',
        label: 'Thử thời gian khác',
      });
    }
  } else if (conversionPrompt) {
    for (const item of input.services)
      nextActions.push({
        type: 'FIND_PROVIDER',
        label: 'Tìm chuyên viên',
        targetId: item.id,
      });
  }

  let nextAction:
    | 'CONTINUE_CONSULTATION'
    | 'OFFER_PROVIDER_SEARCH'
    | 'REQUEST_LOCATION'
    | 'REQUEST_BOOKING_TIME'
    | 'SHOW_PROVIDERS' = 'CONTINUE_CONSULTATION';

  if (input.intent === 'OUT_OF_SCOPE') {
    nextAction = 'CONTINUE_CONSULTATION';
  } else if (input.wantsProvider && service) {
    if (input.requiresServiceSelection) nextAction = 'OFFER_PROVIDER_SEARCH';
    else if (input.needsLocation) nextAction = 'REQUEST_LOCATION';
    else if (input.needsBookingTime) nextAction = 'REQUEST_BOOKING_TIME';
    else if (input.providersCount > 0) nextAction = 'SHOW_PROVIDERS';
    else nextAction = 'REQUEST_BOOKING_TIME';
  } else if (conversionPrompt) {
    nextAction = 'OFFER_PROVIDER_SEARCH';
  }

  return {
    reply,
    conversionPrompt: input.requiresServiceSelection
      ? 'Bạn thích phương án nào hơn? Chọn dịch vụ để mình tìm đúng chuyên viên nhé.'
      : conversionPrompt,
    nextActions,
    nextAction,
    followUpQuestion:
      input.wantsProvider || input.intent === 'OUT_OF_SCOPE'
        ? null
        : input.safeFollowUp,
  };
}

function resolveConsultationReply(
  input: ConsultationOutcomeInput,
  service?: ConsultationOutcomeInput['services'][number],
): string {
  if (input.intent === 'OUT_OF_SCOPE') {
    return 'Mình có thể tư vấn làm đẹp và tra cứu các dịch vụ hiện có trên Lambe. Bạn đang cần hỗ trợ gì về làm đẹp?';
  }
  if (input.wantsProvider) {
    if (input.requiresServiceSelection)
      return 'Mỗi phương án sẽ có chuyên viên và mức giá riêng. Mình sẽ tìm người cung cấp đúng dịch vụ bạn chọn.';
    if (!service) {
      if (input.lookingForMakeupRedo) {
        return 'Mình chưa tìm được dịch vụ phù hợp để làm lại makeup cho bạn lúc này. Bạn có thể thấm nhẹ phần bị lem bằng khăn giấy sạch trong lúc chờ.';
      }
      return 'Mình chưa tìm được dịch vụ phù hợp trong Lambe. Bạn mô tả rõ hơn dịch vụ muốn làm nhé?';
    }
    if (input.needsLocation) {
      if (input.lookingForMakeupRedo) {
        return 'Bạn chọn địa chỉ thuận tiện để gặp chuyên viên nhé. Mình sẽ kiểm tra ai có thể đến làm lại makeup sớm.';
      }
      return `Để tìm người cung cấp ${service.name} phù hợp khu vực của bạn, bạn chọn địa chỉ làm dịch vụ giúp mình nhé.`;
    }
    if (input.needsBookingTime) {
      return `Mình sẽ kiểm tra chuyên viên cung cấp ${service.name}. Bạn muốn làm ngay hay chuẩn bị trước cho một thời điểm cụ thể?`;
    }
    if (input.discoveryDegraded) {
      return 'Hệ thống tìm chuyên viên đang tạm thời gián đoạn. Bạn vui lòng thử lại sau ít phút nhé.';
    }
    if (input.providersCount === 0) {
      return 'Hiện chưa có chuyên viên phù hợp với vị trí và thời gian này. Bạn có thể thử thời gian khác.';
    }
    return 'Mình đã kiểm tra những chuyên viên phù hợp với dịch vụ và thời gian bạn chọn. Bạn có thể so sánh hồ sơ, mức giá và chọn người mình thấy ưng ý; lịch vẫn cần chuyên viên xác nhận.';
  }
  if (input.intent === 'PRICE_INQUIRY') {
    if (service) {
      return `Dịch vụ ${service.name} trong Lambe có khung giá từ ${service.minPriceAmount.toLocaleString('vi-VN')} đến ${service.maxPriceAmount.toLocaleString('vi-VN')} đồng. Giá của từng thợ có thể khác nhau.`;
    }
    return 'Mình chưa xác định được dịch vụ trong hệ thống để báo khung giá. Bạn cho mình biết tên dịch vụ muốn tìm nhé?';
  }
  return (
    input.safeReply ||
    input.safeFollowUp ||
    'Bạn đang muốn làm đẹp cho dịp nào, hay cần giải quyết vấn đề gì cụ thể?'
  );
}
