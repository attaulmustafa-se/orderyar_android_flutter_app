/// Built-in multilingual strings for English (`en`), Urdu (`ur`, RTL), and Roman Urdu (`roman_ur`).
class AppStrings {
  AppStrings(this.code);

  final String code; // 'en', 'ur', 'roman_ur'

  bool get isRtl => code == 'ur';
  String get localeCode => code == 'ur' ? 'ur' : 'en';

  String _pick(String en, String roman, String ur) {
    switch (code) {
      case 'ur':
        return ur;
      case 'roman_ur':
        return roman;
      default:
        return en;
    }
  }

  // Navigation
  String get navHome => _pick('Home', 'Home', 'ہوم');
  String get navMenu => _pick('Menu', 'Menu', 'مینو');
  String get navAi => _pick('AI Agent', 'AI Agent', 'اے آئی ایجنٹ');
  String get navOrders => _pick('Orders', 'Orders', 'آرڈرز');
  String get navProfile => _pick('Profile', 'Profile', 'پروفائل');

  // Common
  String get appName => 'Orderyar';
  String get cancel => _pick('Cancel', 'Cancel', 'منسوخ');
  String get confirm => _pick('Confirm', 'Confirm', 'تصدیق کریں');
  String get apply => _pick('Apply', 'Lagayein', 'لاگو کریں');
  String get remove => _pick('Remove', 'Hatayein', 'ہٹائیں');
  String get retry => _pick('Retry', 'Dobara Koshish', 'دوبارہ کوشش');
  String get save => _pick('Save', 'Save Karein', 'محفوظ کریں');
  String get loading => _pick('Loading...', 'Load ho raha hai...', 'لوڈ ہو رہا ہے...');
  String get close => _pick('Close', 'Band Karein', 'بند کریں');

  // Home
  String get searchHint => _pick('Search biryani, zinger, karahi...', 'Biryani, zinger, karahi talash karein...', 'بریانی، زنگر، کڑاہی تلاش کریں...');
  String get scanQr => _pick('Scan QR', 'QR Scan', 'کیو آر سکین');
  String get vouchers => _pick('Available Vouchers', 'Dastiyab Vouchers', 'دستیاب واؤچرز');
  String get categories => _pick('Categories', 'Aqsaam', 'اقسام');
  String get popular => _pick('Popular Dishes', 'Mashhoor Khanay', 'مشہور کھانے');
  String get viewAll => _pick('View All', 'Sab Dekhein', 'سب دیکھیں');
  String get askAiBanner => _pick('Order with Voice or AI', 'Awaaz ya AI se Order Karein', 'آواز یا اے آئی سے آرڈر کریں');
  String get askAiSubtitle => _pick('Speak in Urdu, Roman Urdu, or English', 'Urdu, Roman Urdu ya English mein bolein', 'اردو، رومن اردو یا انگریزی میں بولیں');

  // Menu & Detail
  String get addToCart => _pick('Add to Cart', 'Cart mein Daalein', 'کارٹ میں شامل کریں');
  String get itemNoteLabel => _pick('Special Instructions (optional)', 'Khas Hidayat (ikhtiyari)', 'خاص ہدایات (اختیاری)');
  String get itemNoteHint => _pick('e.g. No onions, less spicy, extra cheese...', 'Maslan: Pyaaz na daalein, kam mirch...', 'مثلاً پیاز نہ ڈالیں، کم مرچ، اضافی چیز...');
  String get viewInAr => _pick('View in 3D', '3D mein Dekhein', 'تھری ڈی میں دیکھیں');
  String get outOfStock => _pick('Out of Stock', 'Khatam Ho Gaya', 'ختم ہو چکا');
  String get unavailable => _pick('Unavailable', 'Dastiyab Nahin', 'دستیاب نہیں');

  // Cart & Checkout
  String get cart => _pick('Your Cart', 'Aap ka Cart', 'آپ کا کارٹ');
  String get checkout => _pick('Checkout', 'Checkout', 'چیک آؤٹ');
  String get orderType => _pick('Order Type', 'Order ki Qism', 'آرڈر کی قسم');
  String get dineIn => _pick('Dine-in', 'Dine-in', 'ڈائن اِن');
  String get takeaway => _pick('Takeaway', 'Takeaway', 'ٹیک اوے');
  String get delivery => _pick('Delivery', 'Delivery', 'ڈیلیوری');
  String get voucherCode => _pick('Voucher Code', 'Voucher Code', 'واؤچر کوڈ');
  String get enterVoucher => _pick('Enter code (e.g. WELCOME10)', 'Code darj karein (WELCOME10)', 'کوڈ درج کریں (WELCOME10)');
  String get orderNotes => _pick('Order Instructions', 'Order ki Hidayat', 'آرڈر کی ہدایات');
  String get orderNotesHint => _pick('Call before delivery, pack separately...', 'Delivery se pehle call karein...', 'ڈیلیوری سے پہلے کال کریں، الگ پیک کریں...');
  String get subtotal => _pick('Subtotal', 'Subtotal', 'ذیلی کل');
  String get deliveryFee => _pick('Delivery Fee', 'Delivery Charges', 'ڈیلیوری فیس');
  String get discount => _pick('Discount', 'Riyat', 'رعایت');
  String get tax => _pick('Tax', 'Tax', 'ٹیکس');
  String get total => _pick('Total', 'Kul Raqam', 'کل رقم');
  String get placeOrder => _pick('Confirm & Place Order', 'Order Confirm Karein', 'آرڈر کی تصدیق کریں');
  String get emptyCart => _pick('Your cart is empty', 'Aap ka cart khali hai', 'آپ کا کارٹ خالی ہے');

  // Orders & Cancellations
  String get myOrders => _pick('My Orders', 'Mere Orders', 'میرے آرڈرز');
  String get requestCancel => _pick('Request Cancellation', 'Cancel ki Darkhwast', 'منسوخی کی درخواست');
  String get cancelReasonTitle => _pick('Why do you want to cancel?', 'Aap order kyun cancel karna chahte hain?', 'آپ آرڈر کیوں منسوخ کرنا چاہتے ہیں؟');
  String get customReasonHint => _pick('Additional details (optional)', 'Mazeed tafseel (ikhtiyari)', 'مزید تفصیل (اختیاری)');
  String get cancelSubmitted => _pick('Cancellation request submitted for admin approval.', 'Darkhwast admin ki manzoori ke liye bhej di gayi.', 'منسوخی کی درخواست ایڈمن کی منظوری کے لیے بھیج دی گئی۔');
  String get statusPending => _pick('Pending', 'Intezar Mein', 'زیر التواء');
  String get statusPreparing => _pick('Preparing', 'Tayyar Ho Raha Hai', 'تیار ہو رہا ہے');
  String get statusReady => _pick('Ready', 'Tayyar Hai', 'تیار ہے');
  String get statusCompleted => _pick('Completed', 'Mukammal', 'مکمل');
  String get statusCancelled => _pick('Cancelled', 'Mansookh', 'منسوخ شدہ');

  String localizeStatus(String status) {
    switch (status) {
      case 'Pending':
        return statusPending;
      case 'Preparing':
        return statusPreparing;
      case 'Ready':
        return statusReady;
      case 'Completed':
        return statusCompleted;
      case 'Cancelled':
        return statusCancelled;
      default:
        return status;
    }
  }

  // AI Assistant & Voice
  String get aiTitle => _pick('AI Ordering Assistant', 'AI Order Assistant', 'اے آئی آرڈر اسسٹنٹ');
  String get aiInputHint => _pick('Ask or tap mic to order...', 'Likhein ya mic dabayein...', 'لکھیں یا مائیک دبائیں...');
  String get listening => _pick('Listening... speak now', 'Sun raha hoon... bolein', 'سن رہا ہوں... بولیں');
  String get voiceUnavailable => _pick('Speech recognition unavailable on this device. You can type instead.', 'Is device par voice recognition dastiyab nahin. Type kar sakte hain.', 'اس ڈیوائس پر آواز کی شناخت دستیاب نہیں۔ آپ ٹائپ کر سکتے ہیں۔');
  String get confirmOrder => _pick('Confirm Order', 'Order Confirm Karein', 'آرڈر کی تصدیق کریں');
  String get discardDraft => _pick('Discard', 'Hata Dein', 'مسترد کریں');

  // QR
  String get qrTitle => _pick('Scan Table or Menu QR', 'Table ya Menu QR Scan Karein', 'ٹیبل یا مینو کیو آر سکین کریں');
  String get qrHint => _pick('Point camera at the restaurant QR code', 'Camera ko QR code par rakhein', 'کیمرہ کیو آر کوڈ کی طرف رکھیں');
  String get confirmTableTitle => _pick('Confirm Your Table', 'Apni Table Confirm Karein', 'اپنی میز کی تصدیق کریں');

  // Profile & Language
  String get language => _pick('Language', 'Zuban', 'زبان');
  String get signOut => _pick('Sign Out', 'Logout', 'لاگ آؤٹ');
  String get signIn => _pick('Sign In', 'Login Karein', 'لاگ اِن کریں');
}
