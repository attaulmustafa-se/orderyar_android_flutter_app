import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/network/dio_client.dart';
import '../../core/theme/app_theme.dart';
import '../../models/category.dart';
import '../../models/menu_item.dart';
import '../../providers/cart_provider.dart';
import '../../services/menu_service.dart';
import '../../widgets/common/state_views.dart';
import '../../widgets/menu/food_card.dart';

/// Menu browsing, search, category filter, and budget cap screen.
class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key, this.initialCategoryId});

  final String? initialCategoryId;

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

  List<FoodCategory> _categories = <FoodCategory>[];
  List<MenuItem> _items = <MenuItem>[];
  String? _selectedCategoryId;
  double? _maxPrice;
  bool _availableOnly = false;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedCategoryId = widget.initialCategoryId;
    _loadCategories();
    _loadItems();
  }

  @override
  void didUpdateWidget(covariant MenuScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialCategoryId != oldWidget.initialCategoryId) {
      _selectedCategoryId = widget.initialCategoryId;
      _loadItems();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    try {
      final cats = await context.read<MenuService>().fetchCategories();
      if (mounted) setState(() => _categories = cats);
    } catch (_) {}
  }

  Future<void> _loadItems() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await context.read<MenuService>().fetchMenuItems(
            categoryId: _selectedCategoryId,
            search: _searchCtrl.text.trim(),
            availableOnly: _availableOnly,
            maxPrice: _maxPrice,
          );
      if (mounted) setState(() => _items = list);
    } catch (err) {
      if (mounted) setState(() => _error = DioClient.extractErrorMessage(err));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _loadItems);
  }

  void _openBudgetSheet() {
    double tempBudget = _maxPrice ?? 1500;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Text(
                'Filter by Max Dish Price',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              Text(
                'Up to Rs. ${tempBudget.round()}',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.saffron,
                ),
              ),
              Slider(
                min: 150,
                max: 3000,
                divisions: 57,
                value: tempBudget.clamp(150, 3000),
                activeColor: AppTheme.saffron,
                onChanged: (v) => setModalState(() => tempBudget = v),
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        setState(() => _maxPrice = null);
                        Navigator.pop(ctx);
                        _loadItems();
                      },
                      child: const Text('Clear'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        setState(() => _maxPrice = tempBudget.roundToDouble());
                        Navigator.pop(ctx);
                        _loadItems();
                      },
                      child: const Text('Apply'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cartCount = context.watch<CartProvider>().itemCount;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Restaurant Menu'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Budget filter',
            onPressed: _openBudgetSheet,
            icon: Icon(
              Icons.tune_rounded,
              color: _maxPrice != null ? AppTheme.saffron : AppTheme.espresso,
            ),
          ),
          IconButton(
            tooltip: 'Cart',
            onPressed: () => context.push('/cart'),
            icon: Badge(
              isLabelVisible: cartCount > 0,
              backgroundColor: AppTheme.saffron,
              label: Text('$cartCount'),
              child: const Icon(Icons.shopping_bag_outlined),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: <Widget>[
          // Search Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: TextField(
              controller: _searchCtrl,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: 'Search dishes, spicy, bbq, biryani...',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          _loadItems();
                        },
                      )
                    : null,
              ),
            ),
          ),
          // Category Pills + Available Filter
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: const Text('All'),
                    selected: _selectedCategoryId == null,
                    selectedColor: AppTheme.espresso,
                    labelStyle: TextStyle(
                      color: _selectedCategoryId == null ? Colors.white : AppTheme.espresso,
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                    ),
                    onSelected: (_) {
                      setState(() => _selectedCategoryId = null);
                      _loadItems();
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: const Text('Available'),
                    selected: _availableOnly,
                    selectedColor: AppTheme.herbSoft,
                    onSelected: (val) {
                      setState(() => _availableOnly = val);
                      _loadItems();
                    },
                  ),
                ),
                ..._categories.map(
                  (cat) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(cat.name),
                      selected: _selectedCategoryId == cat.id,
                      selectedColor: AppTheme.saffron,
                      labelStyle: TextStyle(
                        color: _selectedCategoryId == cat.id ? Colors.white : AppTheme.espresso,
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                      onSelected: (_) {
                        setState(() => _selectedCategoryId = cat.id);
                        _loadItems();
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // Grid
          Expanded(
            child: _loading
                ? const LoadingView(message: 'Fetching menu from FastAPI...')
                : _error != null
                    ? ErrorStateView(message: _error!, onRetry: _loadItems)
                    : _items.isEmpty
                        ? EmptyStateView(
                            icon: Icons.search_off_rounded,
                            title: 'No dishes found',
                            subtitle: 'Try clearing search terms or raising your budget filter.',
                            action: OutlinedButton(
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() {
                                  _selectedCategoryId = null;
                                  _maxPrice = null;
                                  _availableOnly = false;
                                });
                                _loadItems();
                              },
                              child: const Text('Reset Filters'),
                            ),
                          )
                        : RefreshIndicator(
                            color: AppTheme.saffron,
                            onRefresh: _loadItems,
                            child: GridView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                              itemCount: _items.length,
                              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                crossAxisSpacing: 12,
                                mainAxisSpacing: 12,
                                childAspectRatio: 0.72,
                              ),
                              itemBuilder: (_, idx) => FoodCard(item: _items[idx]),
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}
