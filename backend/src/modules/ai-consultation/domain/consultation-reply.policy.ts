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
  services: Array<{
    id: string;
    name: string;
    minPriceAmount: number;
    maxPriceAmount: number;
  }>;
  providersCount: number;
}

export function buildConsultationOutcome(input: ConsultationOutcomeInput) {
  const service = input.services[0];
  const reply = resolveConsultationReply(input, service);
  const conversionPrompt =
    input.intent === 'CONSULTATION' &&
    input.safeReply &&
    service &&
    !input.safeFollowUp
      ? `Nếu bạn thấy ${service.name} phù hợp, mình có thể tìm chuyên viên gần bạn để tham khảo hồ sơ và mức giá thực tế.`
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
    if (input.needsLocation) {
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
    if (input.needsLocation) nextAction = 'REQUEST_LOCATION';
    else if (input.needsBookingTime) nextAction = 'REQUEST_BOOKING_TIME';
    else if (input.providersCount > 0) nextAction = 'SHOW_PROVIDERS';
    else nextAction = 'REQUEST_BOOKING_TIME';
  } else if (conversionPrompt) {
    nextAction = 'OFFER_PROVIDER_SEARCH';
  }

  return {
    reply,
    conversionPrompt,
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
    return 'Mình là trợ lý chuyên tư vấn làm đẹp và dịch vụ tại nhà trên Lambe nên chưa thể tư vấn chủ đề này. Mình có thể giúp bạn về tóc, makeup, nail, massage hoặc chăm sóc da nhé.';
  }
  if (input.wantsProvider) {
    if (!service) {
      return 'Mình chưa tìm được dịch vụ phù hợp trong Lambe. Bạn mô tả rõ hơn dịch vụ muốn làm nhé?';
    }
    if (input.needsLocation) {
      return 'Mình cần địa chỉ phục vụ để tìm đúng chuyên viên gần bạn.';
    }
    if (input.needsBookingTime) {
      return 'Bạn muốn làm dịch vụ ngay hay đặt trước vào thời gian khác?';
    }
    if (input.discoveryDegraded) {
      return 'Hệ thống tìm chuyên viên đang tạm thời gián đoạn. Bạn vui lòng thử lại sau ít phút nhé.';
    }
    if (input.providersCount === 0) {
      return 'Hiện chưa có chuyên viên phù hợp với vị trí và thời gian này. Bạn có thể thử thời gian khác.';
    }
    return 'Mình đã tìm được một số chuyên viên phù hợp. Bạn có thể xem hồ sơ và chọn người mình thấy ưng ý.';
  }
  if (input.intent === 'PRICE_INQUIRY') {
    if (service) {
      return `Dịch vụ ${service.name} trong Lambe có khung giá từ ${service.minPriceAmount.toLocaleString('vi-VN')} đến ${service.maxPriceAmount.toLocaleString('vi-VN')} đồng. Giá của từng thợ có thể khác nhau.`;
    }
    return 'Mình chưa xác định được dịch vụ trong hệ thống để báo khung giá. Bạn cho mình biết tên dịch vụ muốn tìm nhé?';
  }
  return (
    input.safeReply ||
    'Mình có thể giúp bạn chọn kiểu tóc, makeup hoặc chăm sóc phù hợp. Bạn muốn mình tư vấn điều gì cụ thể hơn?'
  );
}
