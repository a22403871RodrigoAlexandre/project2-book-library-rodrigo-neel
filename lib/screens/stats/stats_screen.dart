import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/book.dart';
import '../../models/reading_stats.dart';
import '../../providers/books_provider.dart';
import '../../services/firestore_service.dart';
import '../../widgets/specific/book_widgets.dart';
import '../detail/book_detail_screen.dart';

/// Estatísticas de leitura, calculadas em tempo real a partir do Firestore.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  // Criados uma vez só, para não reiniciar os streams a cada rebuild
  late final Stream<List<Book>> _allBooksStream;
  late final Stream<List<Book>> _recentBooksStream;

  static const int _recentLimit = 5;

  @override
  void initState() {
    super.initState();
    final provider = context.read<BooksProvider>();
    _allBooksStream = provider.watchAllBooks();
    _recentBooksStream = provider.watchRecentBooks(limit: _recentLimit);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reading statistics')),
      body: StreamBuilder<List<Book>>(
        stream: _allBooksStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return MessageView(
              icon: Icons.cloud_off,
              title: 'Could not load statistics',
              message: FirestoreService.friendlyError(snapshot.error!),
            );
          }

          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final books = snapshot.data!;
          if (books.isEmpty) {
            return const MessageView(
              icon: Icons.bar_chart,
              title: 'No statistics yet',
              message: 'Add some books to see your reading statistics.',
            );
          }

          final stats = ReadingStats.fromBooks(books);

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 700),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _buildSummaryTiles(stats),
                  const SizedBox(height: 24),
                  _SectionTitle('By reading status'),
                  _buildStatusBreakdown(stats),
                  const SizedBox(height: 24),
                  _SectionTitle('Recently updated'),
                  _buildRecentBooks(),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSummaryTiles(ReadingStats stats) {
    final tiles = [
      _StatTile(
        icon: Icons.library_books,
        label: 'Books',
        value: '${stats.totalBooks}',
      ),
      _StatTile(
        icon: Icons.description_outlined,
        label: 'Pages read',
        value: '${stats.pagesRead}',
      ),
      _StatTile(
        icon: Icons.star_outline,
        label: stats.ratedBooks == 0
            ? 'Average rating'
            : 'Avg rating (${stats.ratedBooks} rated)',
        value: stats.averageRating == null
            ? '–'
            : stats.averageRating!.toStringAsFixed(1),
      ),
      _StatTile(
        icon: Icons.category_outlined,
        label: 'Top genre',
        value: stats.favoriteGenre ?? '–',
      ),
    ];

    // 2 colunas no telemóvel, 4 em ecrãs largos
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 600 ? 4 : 2;
        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.4,
          children: tiles,
        );
      },
    );
  }

  Widget _buildStatusBreakdown(ReadingStats stats) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            for (final status in ReadingStatus.values) ...[
              Row(
                children: [
                  Icon(status.icon, size: 18, color: status.color),
                  const SizedBox(width: 8),
                  Expanded(child: Text(status.label)),
                  Text(
                    '${stats.count(status)}',
                    style: theme.textTheme.titleSmall,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: stats.fraction(status),
                  minHeight: 8,
                  color: status.color,
                  backgroundColor: status.color.withValues(alpha: 0.15),
                ),
              ),
              if (status != ReadingStatus.values.last)
                const SizedBox(height: 16),
            ],
          ],
        ),
      ),
    );
  }

  /// Últimos livros alterados: usa uma query com orderBy + limit.
  Widget _buildRecentBooks() {
    return StreamBuilder<List<Book>>(
      stream: _recentBooksStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Text(FirestoreService.friendlyError(snapshot.error!));
        }
        if (!snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        return Card(
          child: Column(
            children: [
              for (final book in snapshot.data!)
                ListTile(
                  leading: BookCover(url: book.coverUrl, width: 32, height: 48),
                  title: Text(
                    book.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    book.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Icon(book.status.icon, color: book.status.color),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => BookDetailScreen(book: book),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    );
  }
}

/// Cartão com um número grande e um rótulo (total, páginas, etc.).
class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(icon, color: theme.colorScheme.primary),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value, style: theme.textTheme.headlineSmall),
                ),
                Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
