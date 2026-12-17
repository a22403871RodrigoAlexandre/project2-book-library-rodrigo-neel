import 'package:flutter/material.dart';

import '../../models/open_library_book.dart';
import '../../services/open_library_service.dart';
import '../../widgets/specific/book_widgets.dart';

/// Pesquisa na Open Library. Ao escolher um resultado, o ecrã fecha
/// e devolve o OpenLibraryBook ao formulário.
class BookSearchScreen extends StatefulWidget {
  const BookSearchScreen({super.key, this.initialQuery = ''});

  /// Texto inicial (ex.: o título já escrito no formulário).
  final String initialQuery;

  @override
  State<BookSearchScreen> createState() => _BookSearchScreenState();
}

class _BookSearchScreenState extends State<BookSearchScreen> {
  late final TextEditingController _queryController;
  final OpenLibraryService _service = OpenLibraryService();

  // Estado local do ecrã (setState): só este ecrã usa estes resultados.
  List<OpenLibraryBook>? _results; // null = ainda não pesquisou
  String? _error;
  bool _isLoading = false;

  // Se o utilizador pesquisar duas vezes seguidas, a resposta mais lenta
  // da primeira pesquisa não pode substituir a da segunda.
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _queryController = TextEditingController(text: widget.initialQuery);
    if (widget.initialQuery.trim().isNotEmpty) _search();
  }

  @override
  void dispose() {
    _queryController.dispose();
    _service.dispose(); // fecha o cliente HTTP
    super.dispose();
  }

  Future<void> _search() async {
    final query = _queryController.text.trim();
    if (query.isEmpty) return;

    FocusScope.of(context).unfocus();
    final requestId = ++_requestId;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final results = await _service.searchBooks(query);
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _results = results;
        _isLoading = false;
      });
    } on OpenLibraryException catch (e) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _error = e.message;
        _isLoading = false;
      });
    } catch (e) {
      // Qualquer outro erro inesperado: mostra uma mensagem em vez de
      // deixar o indicador de carregamento a rodar para sempre
      debugPrint('Unexpected search error: $e');
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _error = 'Something went wrong. Please try again.';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Search Open Library')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  controller: _queryController,
                  autofocus: widget.initialQuery.isEmpty,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _search(),
                  decoration: InputDecoration(
                    hintText: 'Title, author or ISBN',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.arrow_forward),
                      tooltip: 'Search',
                      onPressed: _isLoading ? null : _search,
                    ),
                  ),
                ),
              ),
              Expanded(child: _buildBody()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          MessageView(
            icon: Icons.wifi_off,
            title: 'Search failed',
            message: _error!,
          ),
          FilledButton.icon(
            onPressed: _search,
            icon: const Icon(Icons.refresh),
            label: const Text('Try again'),
          ),
        ],
      );
    }

    final results = _results;
    if (results == null) {
      return const MessageView(
        icon: Icons.travel_explore,
        title: 'Find a book',
        message:
        'Search Open Library to fill in the title, author, pages '
            'and cover automatically.',
      );
    }

    if (results.isEmpty) {
      return const MessageView(
        icon: Icons.search_off,
        title: 'No results',
        message: 'Try a different title or author.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      itemCount: results.length,
      separatorBuilder: (_, _) => const SizedBox(height: 4),
      itemBuilder: (context, index) => _ResultTile(
        book: results[index],
        onTap: () => Navigator.pop(context, results[index]),
      ),
    );
  }
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({required this.book, required this.onTap});

  final OpenLibraryBook book;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final details = [
      if (book.firstPublishYear != null) '${book.firstPublishYear}',
      if (book.pages != null) '${book.pages} pages',
    ].join(' · ');

    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        leading: BookCover(
          url: book.coverUrl(size: 'S'),
          width: 40,
          height: 60,
        ),
        title: Text(book.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          [
            book.authorText.isEmpty ? 'Unknown author' : book.authorText,
            if (details.isNotEmpty) details,
          ].join('\n'),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        isThreeLine: details.isNotEmpty,
        onTap: onTap,
      ),
    );
  }
}