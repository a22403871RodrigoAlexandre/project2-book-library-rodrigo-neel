import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/book.dart';
import '../../providers/books_provider.dart';
import '../../services/firestore_service.dart';
import '../../widgets/specific/book_card.dart';
import '../../widgets/specific/book_widgets.dart';
import '../detail/add_edit_book_screen.dart';
import '../detail/book_detail_screen.dart';
import '../profile/profile_screen.dart';
import '../stats/stats_screen.dart';

class BookListScreen extends StatefulWidget {
  const BookListScreen({super.key});

  @override
  State<BookListScreen> createState() => _BookListScreenState();
}

class _BookListScreenState extends State<BookListScreen> {
  // Estado local deste ecrã (setState); o filtro em si vive no Provider.
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<BooksProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Library'),
        actions: [
          PopupMenuButton<BookSort>(
            icon: const Icon(Icons.sort),
            tooltip: 'Sort by',
            initialValue: provider.sort,
            onSelected: provider.setSort,
            itemBuilder: (_) => [
              for (final sort in BookSort.values)
                CheckedPopupMenuItem(
                  value: sort,
                  checked: sort == provider.sort,
                  child: Text(sort.label),
                ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.bar_chart),
            tooltip: 'Statistics',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const StatsScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.account_circle_outlined),
            tooltip: 'Profile',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ProfileScreen()),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildSearchBar(provider),
          _buildStatusFilters(provider),
          Expanded(child: _buildBookList(provider)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AddEditBookScreen()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Add book'),
      ),
    );
  }

  Widget _buildSearchBar(BooksProvider provider) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: TextField(
        controller: _searchController,
        decoration: InputDecoration(
          hintText: 'Search by title or author',
          prefixIcon: const Icon(Icons.search),
          isDense: true,
          suffixIcon: _searchController.text.isEmpty
              ? null
              : IconButton(
            icon: const Icon(Icons.clear),
            tooltip: 'Clear search',
            onPressed: () {
              setState(_searchController.clear);
              provider.setSearchQuery('');
            },
          ),
        ),
        onChanged: (value) {
          setState(() {}); // atualiza o botão de limpar
          provider.setSearchQuery(value);
        },
      ),
    );
  }

  Widget _buildStatusFilters(BooksProvider provider) {
    Widget chip(String label, ReadingStatus? status) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: ChoiceChip(
          label: Text(label),
          selected: provider.statusFilter == status,
          onSelected: (_) => provider.setStatusFilter(status),
        ),
      );
    }

    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        children: [
          chip('All', null),
          for (final status in ReadingStatus.values) chip(status.label, status),
        ],
      ),
    );
  }

  Widget _buildBookList(BooksProvider provider) {
    return StreamBuilder<List<Book>>(
      stream: provider.booksStream,
      builder: (context, snapshot) {
        // 1. Erro (sem rede, permissões, índice em falta...)
        if (snapshot.hasError) {
          return MessageView(
            icon: Icons.cloud_off,
            title: 'Could not load your books',
            message: FirestoreService.friendlyError(snapshot.error!),
          );
        }

        // 2. A carregar pela primeira vez
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final books = provider.applySearchAndSort(snapshot.data ?? []);

        // 3. Sem resultados
        if (books.isEmpty) {
          return provider.hasActiveFilters
              ? const MessageView(
            icon: Icons.search_off,
            title: 'No books match',
            message: 'Try a different filter or search term.',
          )
              : const MessageView(
            icon: Icons.menu_book,
            title: 'Your library is empty',
            message: 'Tap "Add book" to add your first one.',
          );
        }

        // 4. Lista. Em ecrãs largos (tablet/landscape) passa a grelha.
        return LayoutBuilder(
          builder: (context, constraints) {
            // Espaço em baixo para o botão "Add book" não tapar o último livro
            const padding = EdgeInsets.fromLTRB(12, 4, 12, 88);

            if (constraints.maxWidth >= 700) {
              return GridView.builder(
                padding: padding,
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 450,
                  mainAxisExtent: 130,
                  crossAxisSpacing: 8,
                ),
                itemCount: books.length,
                itemBuilder: (context, index) => _buildCard(books[index]),
              );
            }

            return ListView.builder(
              padding: padding,
              itemCount: books.length,
              itemBuilder: (context, index) => _buildCard(books[index]),
            );
          },
        );
      },
    );
  }

  Widget _buildCard(Book book) {
    return BookCard(
      book: book,
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => BookDetailScreen(book: book)),
      ),
    );
  }
}