export const dashboardCopy = {
  en: {
    archived: 'Archived', published: 'Published', unpublished: 'Not published', unknownCustomer: 'Customer',
    bookingDataUnavailableTitle: 'Bookings unavailable',
    operationalDataUnavailable: 'Booking, receipt and payment data could not be loaded.',
    status: { hold: 'Awaiting receipt', receipt_review: 'Waiting for payment', receipt_retry: 'Replacement requested', confirmed: 'Paid', manual_confirmed: 'Booked', expired: 'Expired', cancelled: 'Cancelled' },
  },
  tr: {
    archived: 'Arşivlendi', published: 'Yayında', unpublished: 'Yayında değil', unknownCustomer: 'Müşteri',
    bookingDataUnavailableTitle: 'Rezervasyonlar kullanılamıyor',
    operationalDataUnavailable: 'Rezervasyon, dekont ve ödeme verileri yüklenemedi.',
    status: { hold: 'Dekont bekleniyor', receipt_review: 'Ödeme bekleniyor', receipt_retry: 'Yeni dekont istendi', confirmed: 'Ödendi', manual_confirmed: 'Rezerve edildi', expired: 'Süresi doldu', cancelled: 'İptal edildi' },
  },
  ar: {
    archived: 'مؤرشف', published: 'منشور', unpublished: 'غير منشور', unknownCustomer: 'زبون',
    bookingDataUnavailableTitle: 'الحجوزات غير متاحة',
    operationalDataUnavailable: 'تعذّر تحميل بيانات الحجوزات والإيصالات والدفعات.',
    status: { hold: 'بانتظار الإيصال', receipt_review: 'بانتظار الدفع', receipt_retry: 'مطلوب إيصال بديل', confirmed: 'مدفوع', manual_confirmed: 'محجوز', expired: 'منتهي', cancelled: 'ملغى' },
  },
} as const;
