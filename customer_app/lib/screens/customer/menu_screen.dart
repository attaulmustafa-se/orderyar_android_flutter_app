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
  String _sortBy = 'popular'; // 'popular' | 'price_asc' | 'price_desc' | 'prep'
  bool _availableOnly = false;
  bool _loading = true;
  String? _error;

  static const List<double> _budgetPresets = <double>[300, 600, 1000, 1500, 2000];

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

  List<MenuItem> get _sortedItems {
    final copy = List<MenuItem>.from(_items);
    if (_sortBy == 'price_asc') {
      copy.sort((a, b) => a.price.compareTo(b.price));
    } else if (_sortBy == 'price_desc') {
      copy.sort((a, b) => b.price.compareTo(a.price));
    } else if (_sortBy == 'prep') {
      copy.sort((a, b) => a.prepTimeMinutes.compareTo(b.prepTimeMinutes));
    }
    return copy;
  }

  int get _activeFilterCount =>
      (_maxPrice != null ? 1 : 0) + (_availableOnly ? 1 : 0) + (_sortBy != 'popular' ? 1 : 0);

  void _openBudgetSheet() {
    double tempBudget = _maxPrice ?? 3000;
    bool tempAvail = _availableOnly;
    String tempSort = _sortBy;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: isDark ? AppTheme.darkSurface : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    const Text(
                      'Filter & Price Budget',
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.saffronSoft,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        tempBudget >= 3000 ? 'Any Price' : '≤ Rs. ${tempBudget.round()}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.saffron,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Slider(
                  min: 150,
                  max: 3000,
                  divisions: 57,
                  value: tempBudget.clamp(150, 3000),
                  activeColor: AppTheme.saffron,
                  onChanged: (v) => setModalState(() => tempBudget = v),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: <Widget>[
                    ChoiceChip(
                      label: const Text('Any'),
                      selected: tempBudget >= 3000,
                      onSelected: (_) => setModalState(() => tempBudget = 3000),
                    ),
                    ..._budgetPresets.map(
                      (p) => ChoiceChip(
                        label: Text('≤ ${p.round()}'),
                        selected: (tempBudget - p).abs() < 1,
                        onSelected: (_) => setModalState(() => tempBudget = p),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),
                const Text('Sort Dishes', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: <MapEntry<String, String>>[
                    const MapEntry('popular', 'Popular'),
                    const MapEntry('price_asc', 'Price: Low → High'),
                    const MapEntry('price_desc', 'Price: High → Low'),
                    const MapEntry('prep', 'Fastest Prep'),
                  ].map(
                    (entry) => ChoiceChip(
                      label: Text(entry.value),
                      selected: tempSort == entry.key,
                      onSelected: (_) => setModalState(() => tempSort = entry.key),
                    ),
                  ).toList(),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('In-Stock / Available Only', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  value: tempAvail,
                  activeThumbColor: AppTheme.saffron,
                  onChanged: (v) => setModalState(() => tempAvail = v),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          setState(() {
                            _maxPrice = null;
                            _availableOnly = false;
                            _sortBy = 'popular';
                          });
                          Navigator.pop(ctx);
                          _loadItems();
                        },
                        child: const Text('Reset All'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          setState(() {
                            _maxPrice = tempBudget >= 3000 ? null : tempBudget.roundToDouble();
                            _availableOnly = tempAvail;
                            _sortBy = tempSort;
                          });
                          Navigator.pop(ctx);
                          _loadItems();
                        },
                        child: const Text('Apply Filters'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cartCount = context.watch<CartProvider>().itemCount;
    final visibleItems = _sortedItems;
    final filterCount = _activeFilterCount;

    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Orderyar Bistro', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppTheme.muted)),
            Text('Our Kitchen Menu', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
          ],
        ),
        actions: <Widget>[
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
          // Search Bar + Prominent Filter & Budget Button
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Row(
              children: <Widget>[
                Expanded(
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
                const SizedBox(width: 10),
                Badge(
                  isLabelVisible: filterCount > 0,
                  backgroundColor: AppTheme.amberWarm,
                  label: Text('$filterCount', style: const TextStyle(color: AppTheme.espresso, fontSize: 10, fontWeight: FontWeight.w800)),
                  child: SizedBox(
                    height: 50,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.saffron,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                      ),
                      onPressed: _openBudgetSheet,
                      icon: const Icon(Icons.tune_rounded, size: 18),
                      label: const Text('Price'),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Quick Visible Price Preset Pills
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    label: const Text('All Prices', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                    selected: _maxPrice == null,
                    selectedColor: AppTheme.saffronSoft,
                    onSelected: (_) {
                      setState(() => _maxPrice = null);
                      _loadItems();
                    },
                  ),
                ),
                ..._budgetPresets.map(
                  (preset) {
                    final selected = _maxPrice != null && (_maxPrice! - preset).abs() < 1;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          'Under Rs. ${preset.round()}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: selected ? AppTheme.saffronDark : null,
                          ),
                        ),
                        selected: selected,
                        selectedColor: AppTheme.saffronSoft,
                        onSelected: (_) {
                          setState(() => _maxPrice = selected ? null : preset);
                          _loadItems();
                        },
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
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
                ? const LoadingView(message: 'Preparing today’s fresh menu...')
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
                                  _sortBy = 'popular';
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
                              padding: const EdgeInsets.fromLTRB(16, 6, 16, 108),
                              itemCount: visibleItems.length,
                              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                crossAxisSpacing: 12,
                                mainAxisSpacing: 12,
                                childAspectRatio: 0.72,
                              ),
                              itemBuilder: (_, idx) => FoodCard(item: visibleItems[idx]),
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}
