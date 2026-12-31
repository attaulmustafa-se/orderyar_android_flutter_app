import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orderyar/app.dart';
import 'package:orderyar/core/l10n/app_strings.dart';
import 'package:orderyar/core/network/dio_client.dart';
import 'package:orderyar/core/utils/formatters.dart';
import 'package:orderyar/models/cart_item.dart';
import 'package:orderyar/models/menu_item.dart';
import 'package:orderyar/providers/cart_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('Orderyar app boots into Splash Screen', (WidgetTester tester) async {
    await tester.pumpWidget(const OrderyarApp());
    expect(find.text('ORDERYAR'), findsOneWidget);
    expect(find.text('Crafted Fresh · Served Effortlessly'), findsOneWidget);
    expect(find.text('Opening your table...'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2200));
    await tester.pump(const Duration(milliseconds: 4200));
  });

  test('AppFormatters formats PKR amounts cleanly', () {
    expect(AppFormatters.formatPkr(1500), 'Rs. 1,500');
    expect(AppFormatters.formatPkr(249.5), 'Rs. 249.50');
  });

  test('CartProvider caps quantity to live stock, checks budget, and syncs backend prices', () {
    final cart = CartProvider();
    const burger = MenuItem(
      id: 'item-1',
      name: 'Crispy Zinger Burger',
      slug: 'crispy-zinger-burger',
      description: 'Crispy fillet burger',
      categoryId: 'cat-1',
      price: 520,
      currency: 'PKR',
      isAvailable: true,
      imageUrl: 'https://example.com/burger.jpg',
      stockQuantity: 3,
    );

    expect(cart.addItem(burger, quantity: 5), isTrue);
    expect(cart.quantityOf('item-1'), 3);
    expect(cart.total, 1560);

    cart.syncStockResults(<Map<String, dynamic>>[
      <String, dynamic>{
        'menu_item_id': 'item-1',
        'name': 'Crispy Zinger Burger',
        'unit_price': 550.0,
        'available_stock': 3,
        'is_menu_available': true,
      },
    ]);
    expect(cart.backendVerified, isTrue);
    expect(cart.total, 1650);

    final serialized = cart.items.first.toJson();
    final restored = CartItem.fromJson(serialized);
    expect(restored.menuItem.price, 550.0);
    expect(restored.quantity, 3);
  });

  test('DioClient extracts clear user-friendly errors for offline, 401, 409, and 503', () {
    final req = RequestOptions(path: '/test');

    final offline = DioException(requestOptions: req, type: DioExceptionType.connectionError);
    expect(DioClient.extractErrorMessage(offline), contains('No internet connection'));

    final stockConflict = DioException(
      requestOptions: req,
      response: Response<Map<String, dynamic>>(
        requestOptions: req,
        statusCode: 409,
        data: <String, dynamic>{'detail': 'Insufficient', 'requested': 5, 'available': 2},
      ),
    );
    expect(DioClient.extractErrorMessage(stockConflict), contains('only 2 available'));

    final expired = DioException(
      requestOptions: req,
      response: Response<Map<String, dynamic>>(requestOptions: req, statusCode: 401),
    );
    expect(DioClient.extractErrorMessage(expired), contains('expired'));

    final aiDown = DioException(
      requestOptions: req,
      response: Response<Map<String, dynamic>>(requestOptions: req, statusCode: 503),
    );
    expect(DioClient.extractErrorMessage(aiDown), contains('AI assistant'));
  });

  test('Multilingual strings, item notes, table QR state, and optional AR flag work', () {
    expect(AppStrings('ur').isRtl, isTrue);
    expect(AppStrings('roman_ur').isRtl, isFalse);
    expect(AppStrings('en').navMenu, 'Menu');
    expect(AppStrings('ur').navMenu, 'مینو');

    const arDish = MenuItem(
      id: 'ar-1',
      name: 'Zinger',
      slug: 'zinger',
      description: 'Crispy',
      categoryId: 'cat-1',
      price: 520,
      currency: 'PKR',
      isAvailable: true,
      imageUrl: '/uploads/menu/a.png',
      stockQuantity: 10,
      arEnabled: true,
      model3dUrl: '/uploads/models/zinger.glb',
    );
    expect(arDish.hasArModel, isTrue);

    final cart = CartProvider();
    cart.addItem(arDish, quantity: 2, notes: 'Ek mein mayo mat dalna');
    expect(cart.items.first.notes, 'Ek mein mayo mat dalna');
    cart.setTableFromQr(qrToken: 'oyqr_token_1234', tableNumber: '4');
    expect(cart.orderType, 'dine_in');
    expect(cart.tableNumber, '4');
    cart.updateItemNotes('ar-1', 'Extra cheese');
    expect(cart.items.first.notes, 'Extra cheese');
  });
}
