import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/menu_provider.dart';
import '../../widgets/common/state_views.dart';

/// Live Categories browsing screen linked to FastAPI `/categories` & `/menu`.
class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final menu = context.read<MenuProvider>();
      if (menu.categories.isEmpty && !menu.loading) {
        menu.loadMenu();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final menu = context.watch<MenuProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Food Categories')),
      body: menu.loading && menu.categories.isEmpty
          ? const LoadingView(message: 'Loading categories...')
          : menu.error != null && menu.categories.isEmpty
              ? ErrorStateView(message: menu.error!, onRetry: () => menu.loadMenu())
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: menu.categories.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (_, idx) {
                    final cat = menu.categories[idx];
                    final catItems =
                        menu.items.where((i) => i.categoryId == cat.id).toList();
                    final catImgUrl = cat.imageUrl ?? (catItems.isNotEmpty ? catItems.first.imageUrl : '');
                    final catAsset = cat.fallbackAsset;
                    return Card(
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => context.go('/menu?category=${cat.id}'),
                        child: Row(
                          children: <Widget>[
                            SizedBox(
                              height: 92,
                              width: 100,
                              child: cat.imageUrl != null
                                  ? Image.network(
                                      cat.imageUrl!,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => catAsset != null
                                          ? Image.asset(catAsset, fit: BoxFit.cover)
                                          : Container(
                                              color: AppTheme.sandSoft,
                                              child: const Icon(Icons.grid_view_rounded, color: AppTheme.saffron),
                                            ),
                                    )
                                  : catAsset != null
                                      ? Image.asset(catAsset, fit: BoxFit.cover)
                                      : catImgUrl.isNotEmpty
                                          ? Image.network(
                                              catImgUrl,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, _, _) => Container(
                                                color: AppTheme.sandSoft,
                                                child: const Icon(Icons.grid_view_rounded, color: AppTheme.saffron),
                                              ),
                                            )
                                          : Container(
                                              color: AppTheme.sandSoft,
                                              child: const Icon(Icons.grid_view_rounded, color: AppTheme.saffron),
                                            ),
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      cat.name,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.espresso,
                                      ),
                                    ),
                                    if (cat.description != null) ...<Widget>[
                                      const SizedBox(height: 3),
                                      Text(
                                        cat.description!,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12, color: AppTheme.muted),
                                      ),
                                    ],
                                    const SizedBox(height: 4),
                                    Text(
                                      '${catItems.length} dishes',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.saffron,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const Padding(
                              padding: EdgeInsets.only(right: 12),
                              child: Icon(Icons.chevron_right_rounded, color: AppTheme.muted),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
