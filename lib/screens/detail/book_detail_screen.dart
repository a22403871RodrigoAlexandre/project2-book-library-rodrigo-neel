import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/book.dart';
import '../../providers/books_provider.dart';
import '../../services/firestore_service.dart';
import '../../widgets/specific/book_widgets.dart';
import '../../widgets/common/dialogs.dart';
import 'add_edit_book_screen.dart';

/// Toda a informação de um livro, com ações de editar e apagar.
/// Ouve o documento em tempo real: depois de editar (ou se o livro
/// mudar noutro dispositivo) o ecrã atualiza sozinho.
class BookDetailScreen extends StatefulWidget {
  const BookDetailScreen({super.key, required this.book});

  /// Livro vindo da lista; serve de valor inicial enquanto o stream arranca.
  final Book book;

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  // Criado uma vez só; se fosse no build, o stream reiniciava a cada rebuild.
  late final Stream<Book?> _bookStream;

  // Enquanto apaga, o stream emite null logo a seguir (o Firestore aplica
  // a alteração localmente primeiro). Isto evita mostrar "livro apagado".
  bool _isDeleting = false;

  @override
  void initState() {
    super.initState();
    _bookStream = context.read<BooksProvider>().watchBook(widget.book.id!);
  }

  // ------------------------------------------------------------ AÇÕES

  Future<void> _edit(Book book) {
    return Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AddEditBookScreen(book: book)),
    );
  }

  Future<void> _delete(Book book) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete book?',
      message:
          '"${book.title}" will be permanently removed from your '
          'library. This cannot be undone.',
      confirmLabel: 'Delete',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    // Guardados antes do await: depois dele o context pode já não ser válido
    final provider = context.read<BooksProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    setState(() => _isDeleting = true);

    try {
      await provider.deleteBook(book.id!);
      messenger.showSnackBar(
        SnackBar(content: Text('"${book.title}" deleted')),
      );
      navigator.pop();
    } on BookServiceException catch (e) {
      if (e.isOffline) {
        // Sem rede o delete fica pendente e sincroniza depois
        messenger.showSnackBar(SnackBar(content: Text(e.message)));
        navigator.pop();
        return;
      }
      if (!mounted) return;
      setState(() => _isDeleting = false);
      await showErrorDialog(context, 'Failed to delete book: ${e.message}');
    }
  }

  // ------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Book?>(
      stream: _bookStream,
      initialData: widget.book,
      builder: (context, snapshot) {
        final book = snapshot.data;

        if (_isDeleting) {
          return _buildScaffold(
            body: const Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError) {
          return _buildScaffold(
            body: MessageView(
              icon: Icons.cloud_off,
              title: 'Could not load this book',
              message: FirestoreService.friendlyError(snapshot.error!),
            ),
          );
        }

        // Apagado noutro dispositivo enquanto este ecrã estava aberto
        if (book == null) {
          return _buildScaffold(
            body: const MessageView(
              icon: Icons.delete_outline,
              title: 'Book not found',
              message: 'This book was deleted.',
            ),
          );
        }

        return _buildScaffold(
          actions: [
            IconButton(
              icon: const Icon(Icons.edit),
              tooltip: 'Edit',
              onPressed: () => _edit(book),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Delete',
              onPressed: () => _delete(book),
            ),
          ],
          body: _BookDetails(book: book),
        );
      },
    );
  }

  Widget _buildScaffold({required Widget body, List<Widget>? actions}) {
    return Scaffold(
      appBar: AppBar(title: const Text('Book details'), actions: actions),
      body: body,
    );
  }
}

/// Conteúdo do ecrã: cabeçalho, informação, notas e datas.
class _BookDetails extends StatelessWidget {
  const _BookDetails({required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      // Em tablets o conteúdo não estica de ponta a ponta
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 700),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildHeader(theme),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: _InfoTile(
                    icon: Icons.category_outlined,
                    label: 'Genre',
                    value: book.genre,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _InfoTile(
                    icon: Icons.description_outlined,
                    label: 'Pages',
                    value: book.pages.toString(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text('Personal notes', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  book.notes.isEmpty ? 'No notes yet.' : book.notes,
                  style: book.notes.isEmpty
                      ? theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontStyle: FontStyle.italic,
                        )
                      : theme.textTheme.bodyLarge,
                ),
              ),
            ),
            const SizedBox(height: 24),
            _buildDates(theme),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(ThemeData theme) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BookCover(url: book.coverUrl, width: 100, height: 150),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(book.title, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 4),
              Text(
                book.author,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              StatusChip(status: book.status),
              const SizedBox(height: 12),
              book.rating > 0
                  ? RatingStars(rating: book.rating, size: 22)
                  : Text(
                      'Not rated',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDates(ThemeData theme) {
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Added: ${_formatDate(book.createdAt)}', style: style),
        const SizedBox(height: 2),
        Text('Last updated: ${_formatDate(book.updatedAt)}', style: style),
      ],
    );
  }

  /// Ex.: "4 Nov 2026, 14:05". Feito à mão para não precisar do pacote intl.
  static String _formatDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final local = date.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.day} ${months[local.month - 1]} ${local.year}, '
        '$hour:$minute';
  }
}

/// Pequeno cartão com um ícone, um rótulo e um valor (género, páginas).
class _InfoTile extends StatelessWidget {
  const _InfoTile({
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
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(icon, color: theme.colorScheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: theme.textTheme.labelMedium),
                  Text(
                    value,
                    style: theme.textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
