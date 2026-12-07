import 'package:material_ui/material_ui.dart';

import 'core/app_theme.dart';
import 'features/catalog/presentation/catalog_screen.dart';

class EndingArchiveApp extends StatelessWidget {
  const EndingArchiveApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Ending Archive',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: ThemeMode.system,
        home: const CatalogScreen(),
      );
}
