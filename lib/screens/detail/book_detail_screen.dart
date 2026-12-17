import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/book.dart';
import '../../models/open_library_book.dart';
import '../../models/reading_session.dart';
import '../../providers/books_provider.dart';
import '../../services/firestore_service.dart';
import '../../services/open_library_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/common/dialogs.dart';
import '../../widgets/specific/book_widgets.dart';
import 'add_edit_book_screen.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Toda a informação de um livro: progresso de leitura, dados da
/// Open Library (descrição e sugestões) e as ações de editar e apagar.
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
  // Criados uma vez só; se fossem no build, reiniciavam a cada rebuild.
  late final Stream<Book?> _bookStream;
  late final Stream<List<ReadingSession>> _sessionsStream;

  // Open Library: os pedidos são feitos uma vez, ao abrir o ecrã
  final OpenLibraryService _api = OpenLibraryService();
  late final Future<OpenLibraryWorkDetails?> _detailsFuture;
  late final Future<List<OpenLibraryBook>> _similarFuture;

  // Enquanto apaga, o stream emite null logo a seguir (o Firestore aplica
  // a alteração localmente primeiro). Isto evita mostrar "livro apagado".
  bool _isDeleting = false;

  @override
  void initState() {
    super.initState();
    final provider = context.read<BooksProvider>();
    _bookStream = provider.watchBook(widget.book.id!);
    _sessionsStream = provider.watchSessions(widget.book.id!);

    final workKey = widget.book.workKey;
    _detailsFuture =
    workKey == null ? Future.value(null) : _api.getWorkDetails(workKey);
    _similarFuture = _api.getSimilarBooks(
      widget.book.genre,
      excludeTitle: widget.book.title,
    );
  }

  @override
  void dispose() {
    _api.dispose(); // fecha o cliente HTTP
    super.dispose();
  }

  // ------------------------------------------------------------ AÇÕES

  Future<void> _edit(Book book) {
    return Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AddEditBookScreen(book: book)),
    );
  }

  /// Abre o formulário já preenchido com o livro sugerido.
  Future<void> _addSuggestion(OpenLibraryBook suggestion, String genre) {
    return Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddEditBookScreen(
          prefill: suggestion,
          prefillGenre: genre,
        ),
      ),
    );
  }

  /// Mostra um QR code com o link do livro na Open Library.
  /// Com a câmara normal do telemóvel abre a página do livro;
  /// com o "Scan" do Book Tracker, adiciona o livro à biblioteca.
  /// Mostra um QR code com o link do livro na Open Library.
  /// Com a câmara normal do telemóvel abre a página do livro;
  /// com o "Scan" do Book Tracker, adiciona o livro à biblioteca.
  void _shareAsQr(Book book) {
    final link = 'https://openlibrary.org/isbn/${book.isbn}';

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(book.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Tamanho fixo: o AlertDialog mede o conteúdo antes de o
            // desenhar, e o QrImageView sozinho não sabe dizer o tamanho
            SizedBox(
              width: 244,
              height: 244,
              child: Container(
                // Fundo branco: os leitores precisam de contraste,
                // mesmo quando a app está em modo escuro
                color: Colors.white,
                padding: const EdgeInsets.all(12),
                child: QrImageView(
                  data: link,
                  version: QrVersions.auto,
                  size: 220,
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Ask a friend to scan this code with Book Tracker '
                  'to add this book to their library.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _logSession(Book book) async {
    final input = await showDialog<({int endPage, int minutes})>(
      context: context,
      builder: (_) => _LogSessionDialog(book: book),
    );
    if (input == null || !mounted) return;

    try {
      await context.read<BooksProvider>().logReadingSession(
        book.id!,
        endPage: input.endPage,
        minutes: input.minutes,
      );
      if (!mounted) return;
      showSnack(
        context,
        input.endPage == book.pages
            ? 'Congratulations, you finished "${book.title}"!'
            : 'Reading session saved',
      );
    } on BookServiceException catch (e) {
      if (!mounted) return;
      showSnack(context, e.message, isError: true);
    }
  }

  Future<void> _delete(Book book) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete book?',
      message:
      '"${book.title}" and its reading sessions will be permanently '
          'removed from your library. This cannot be undone.',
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
            // Só dá para partilhar livros com ISBN
            if (book.isbn != null)
              IconButton(
                icon: const Icon(Icons.qr_code),
                tooltip: 'Share as QR code',
                onPressed: () => _shareAsQr(book),
              ),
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
          body: _BookDetails(
            book: book,
            sessionsStream: _sessionsStream,
            detailsFuture: _detailsFuture,
            similarFuture: _similarFuture,
            onLogSession: () => _logSession(book),
            onAddSuggestion: (suggestion) =>
                _addSuggestion(suggestion, book.genre),
          ),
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

/// Conteúdo do ecrã: cabeçalho, progresso, informação, notas, descrição,
/// sessões, sugestões e datas.
class _BookDetails extends StatelessWidget {
  const _BookDetails({
    required this.book,
    required this.sessionsStream,
    required this.detailsFuture,
    required this.similarFuture,
    required this.onLogSession,
    required this.onAddSuggestion,
  });

  final Book book;
  final Stream<List<ReadingSession>> sessionsStream;
  final Future<OpenLibraryWorkDetails?> detailsFuture;
  final Future<List<OpenLibraryBook>> similarFuture;
  final VoidCallback onLogSession;
  final ValueChanged<OpenLibraryBook> onAddSuggestion;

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
            _ReadingProgressCard(book: book, onLogSession: onLogSession),
            const SizedBox(height: 16),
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
            _AboutBookSection(
              future: detailsFuture,
              hasWorkKey: book.workKey != null,
            ),
            _ReadingSessionsList(stream: sessionsStream),
            const SizedBox(height: 24),
            _SimilarBooksSection(
              future: similarFuture,
              genre: book.genre,
              onAdd: onAddSuggestion,
            ),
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

/// Barra de progresso com o botão para registar uma sessão de leitura.
class _ReadingProgressCard extends StatelessWidget {
  const _ReadingProgressCard({required this.book, required this.onLogSession});

  final Book book;
  final VoidCallback onLogSession;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final finished = book.status == ReadingStatus.completed;
    final percent = (book.progress * 100).round();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('Reading progress', style: theme.textTheme.titleMedium),
                const Spacer(),
                Text(
                  '$percent%',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: book.progress,
                minHeight: 10,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${book.pagesRead} of ${book.pages} pages',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            if (finished)
              const Row(
                children: [
                  Icon(Icons.emoji_events_outlined, color: Colors.amber),
                  SizedBox(width: 8),
                  Text('You finished this book'),
                ],
              )
            else
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  onPressed: book.pages > 0 ? onLogSession : null,
                  icon: const Icon(Icons.timer_outlined),
                  label: const Text('Log reading session'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Descrição e assuntos do livro, vindos da Open Library (/works/{id}).
/// Só aparece se o livro tiver workKey e a Open Library tiver descrição.
class _AboutBookSection extends StatelessWidget {
  const _AboutBookSection({required this.future, required this.hasWorkKey});

  final Future<OpenLibraryWorkDetails?> future;
  final bool hasWorkKey;

  @override
  Widget build(BuildContext context) {
    if (!hasWorkKey) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final header = Text('About this book', style: theme.textTheme.titleMedium);

    return FutureBuilder<OpenLibraryWorkDetails?>(
      future: future,
      builder: (context, snapshot) {
        final Widget content;

        if (snapshot.connectionState == ConnectionState.waiting) {
          content = const LinearProgressIndicator();
        } else if (snapshot.hasError) {
          final error = snapshot.error;
          content = Text(
            error is OpenLibraryException
                ? error.message
                : 'Could not load the description.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontStyle: FontStyle.italic,
            ),
          );
        } else {
          final details = snapshot.data;
          final description = details?.description;
          // Sem descrição na Open Library: a secção não aparece
          if (details == null || description == null) {
            return const SizedBox.shrink();
          }

          content = Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ExpandableText(text: description),
                  if (details.subjects.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final subject in details.subjects.take(5))
                          Chip(
                            label: Text(subject),
                            visualDensity: VisualDensity.compact,
                            labelStyle: theme.textTheme.labelSmall,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              header,
              const SizedBox(height: 8),
              content,
              const SizedBox(height: 4),
              Text(
                'Source: Open Library',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Texto que mostra só as primeiras linhas, com um botão para ver tudo.
/// Estado local (setState): só este widget precisa de saber se está aberto.
class _ExpandableText extends StatefulWidget {
  const _ExpandableText({required this.text});

  final String text;

  @override
  State<_ExpandableText> createState() => _ExpandableTextState();
}

class _ExpandableTextState extends State<_ExpandableText> {
  static const int _collapsedLines = 6;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    // Só vale a pena o botão se o texto for comprido
    final isLong = widget.text.length > 300;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.text,
          style: style,
          maxLines: _expanded || !isLong ? null : _collapsedLines,
          overflow: _expanded || !isLong ? null : TextOverflow.ellipsis,
        ),
        if (isLong)
          TextButton(
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            onPressed: () => setState(() => _expanded = !_expanded),
            child: Text(_expanded ? 'Show less' : 'Show more'),
          ),
      ],
    );
  }
}

/// Lista das sessões de leitura do livro, em tempo real.
class _ReadingSessionsList extends StatelessWidget {
  const _ReadingSessionsList({required this.stream});

  final Stream<List<ReadingSession>> stream;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mutedStyle = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontStyle: FontStyle.italic,
    );

    return StreamBuilder<List<ReadingSession>>(
      stream: stream,
      builder: (context, snapshot) {
        final Widget content;

        if (snapshot.hasError) {
          content = Text(
            FirestoreService.friendlyError(snapshot.error!),
            style: TextStyle(color: theme.colorScheme.error),
          );
        } else if (!snapshot.hasData) {
          content = const LinearProgressIndicator();
        } else if (snapshot.data!.isEmpty) {
          content = Text('No reading sessions yet.', style: mutedStyle);
        } else {
          content = Card(
            child: Column(
              children: [
                for (final session in snapshot.data!)
                  ListTile(
                    leading: CircleAvatar(
                      child: Text(
                        '+${session.pagesRead}',
                        style: theme.textTheme.labelSmall,
                      ),
                    ),
                    title: Text(
                      'Page ${session.startPage} → ${session.endPage}',
                    ),
                    subtitle: Text(
                      '${session.durationMinutes} min · '
                          '${formatDate(session.date)}',
                    ),
                  ),
              ],
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Reading sessions', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            content,
          ],
        );
      },
    );
  }
}

/// Livros do mesmo género vindos da Open Library (/subjects/{assunto}).
/// Tocar num deles abre o formulário já preenchido para o adicionar.
class _SimilarBooksSection extends StatelessWidget {
  const _SimilarBooksSection({
    required this.future,
    required this.genre,
    required this.onAdd,
  });

  final Future<List<OpenLibraryBook>> future;
  final String genre;
  final ValueChanged<OpenLibraryBook> onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mutedStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return FutureBuilder<List<OpenLibraryBook>>(
      future: future,
      builder: (context, snapshot) {
        final Widget content;

        if (snapshot.connectionState == ConnectionState.waiting) {
          content = const SizedBox(
            height: 80,
            child: Center(child: CircularProgressIndicator()),
          );
        } else if (snapshot.hasError) {
          final error = snapshot.error;
          content = Text(
            error is OpenLibraryException
                ? error.message
                : 'Could not load suggestions.',
            style: mutedStyle,
          );
        } else {
          final books = snapshot.data ?? [];
          // Sem sugestões para este género: a secção não aparece
          if (books.isEmpty) return const SizedBox.shrink();

          content = SizedBox(
            height: 230,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: books.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) => _SuggestionCard(
                book: books[index],
                onTap: () => onAdd(books[index]),
              ),
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('You might also like', style: theme.textTheme.titleMedium),
              const SizedBox(height: 2),
              Text(
                'More $genre books from Open Library. '
                    'Tap one to add it to your library.',
                style: mutedStyle,
              ),
              const SizedBox(height: 12),
              content,
            ],
          ),
        );
      },
    );
  }
}

/// Um livro sugerido: capa, título e autor.
class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard({required this.book, required this.onTap});

  final OpenLibraryBook book;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SizedBox(
      width: 110,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BookCover(url: book.coverUrl(size: 'M'), width: 110, height: 160),
            const SizedBox(height: 6),
            Text(
              book.title,
              style: theme.textTheme.labelLarge,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            if (book.authorText.isNotEmpty)
              Text(
                book.authorText,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
      ),
    );
  }
}

/// Diálogo para registar uma sessão: até que página leu e quantos minutos.
/// Valida aqui para dar feedback logo; a transaction volta a validar com
/// os dados do servidor antes de gravar.
class _LogSessionDialog extends StatefulWidget {
  const _LogSessionDialog({required this.book});

  final Book book;

  @override
  State<_LogSessionDialog> createState() => _LogSessionDialogState();
}

class _LogSessionDialogState extends State<_LogSessionDialog> {
  final _formKey = GlobalKey<FormState>();
  final _pageController = TextEditingController();
  final _minutesController = TextEditingController(text: '30');

  @override
  void dispose() {
    _pageController.dispose();
    _minutesController.dispose();
    super.dispose();
  }

  String? _validatePage(String? value) {
    final page = int.tryParse(value?.trim() ?? '');
    if (page == null) return 'Enter a page number';
    if (page <= widget.book.currentPage) {
      return 'Must be after page ${widget.book.currentPage}';
    }
    if (page > widget.book.pages) {
      return 'This book has ${widget.book.pages} pages';
    }
    return null;
  }

  String? _validateMinutes(String? value) {
    final minutes = int.tryParse(value?.trim() ?? '');
    if (minutes == null || minutes <= 0) return 'Enter the minutes you read';
    if (minutes > 1440) return 'That is more than a day';
    return null;
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, (
    endPage: int.parse(_pageController.text.trim()),
    minutes: int.parse(_minutesController.text.trim()),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final book = widget.book;

    return AlertDialog(
      title: const Text('Log reading session'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('You are on page ${book.currentPage} of ${book.pages}.'),
            const SizedBox(height: 16),
            TextFormField(
              controller: _pageController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Page you stopped at',
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              textInputAction: TextInputAction.next,
              validator: _validatePage,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _minutesController,
              decoration: const InputDecoration(
                labelText: 'Minutes read',
                suffixText: 'min',
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onFieldSubmitted: (_) => _save(),
              validator: _validateMinutes,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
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