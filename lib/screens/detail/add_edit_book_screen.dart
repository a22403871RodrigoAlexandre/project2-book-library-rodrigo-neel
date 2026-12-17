import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../models/book.dart';
import '../../models/open_library_book.dart';
import '../../providers/books_provider.dart';
import '../../services/firestore_service.dart';
import '../../services/open_library_service.dart';
import '../../services/storage_service.dart';
import '../../widgets/common/dialogs.dart';
import '../../widgets/specific/book_widgets.dart';
import '../scanner/barcode_scanner_screen.dart';
import '../search/book_search_screen.dart';

/// Formulário único para adicionar e editar livros.
/// - Sem `book` é um livro novo; com `book` os campos vêm preenchidos.
/// - Com `prefill` (livro novo), começa preenchido com dados da Open Library,
///   por exemplo quando se adiciona um livro sugerido.
/// Ao gravar com sucesso, o ecrã fecha e devolve o livro gravado.
class AddEditBookScreen extends StatefulWidget {
  const AddEditBookScreen({
    super.key,
    this.book,
    this.prefill,
    this.prefillGenre,
  });

  final Book? book;
  final OpenLibraryBook? prefill;
  final String? prefillGenre;

  @override
  State<AddEditBookScreen> createState() => _AddEditBookScreenState();
}

class _AddEditBookScreenState extends State<AddEditBookScreen> {
  final _formKey = GlobalKey<FormState>();

  // Estado local do formulário (setState): só interessa a este ecrã
  // até o utilizador carregar em Save.
  late final TextEditingController _titleController;
  late final TextEditingController _authorController;
  late final TextEditingController _pagesController;
  late final TextEditingController _notesController;
  late String _genre;
  late final String _initialGenre; // para saber se o género foi alterado
  late ReadingStatus _status;
  late int _rating;
  String? _coverUrl; // capa já com URL (Open Library ou Storage)
  File? _pickedCover; // foto tirada/escolhida, ainda por enviar
  String? _isbn; // vem do código de barras ou da Open Library
  String? _workKey; // permite ir buscar a descrição à Open Library
  bool _isSaving = false;
  bool _isLookingUp = false; // a procurar um ISBN na Open Library
  double? _uploadProgress; // 0.0 a 1.0 enquanto envia a foto

  final OpenLibraryService _api = OpenLibraryService();

  bool get _isEditing => widget.book != null;

  @override
  void initState() {
    super.initState();
    final book = widget.book;

    _titleController = TextEditingController(text: book?.title ?? '');
    _authorController = TextEditingController(text: book?.author ?? '');
    _pagesController = TextEditingController(
      text: book != null && book.pages > 0 ? book.pages.toString() : '',
    );
    _notesController = TextEditingController(text: book?.notes ?? '');

    // Se o género não estiver na lista, o Dropdown rebentava.
    final startGenre = book?.genre ?? widget.prefillGenre;
    _initialGenre =
    startGenre != null && kGenres.contains(startGenre) ? startGenre : 'Other';
    _genre = _initialGenre;
    _status = book?.status ?? ReadingStatus.wantToRead;
    _rating = book?.rating ?? 0;
    _coverUrl = book?.coverUrl;
    _isbn = book?.isbn;
    _workKey = book?.workKey;

    // Livro novo vindo de uma sugestão: começa já preenchido
    final prefill = widget.prefill;
    if (book == null && prefill != null) _applyOpenLibraryBook(prefill);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _authorController.dispose();
    _pagesController.dispose();
    _notesController.dispose();
    _api.dispose(); // fecha o cliente HTTP
    super.dispose();
  }

  // ------------------------------------------------------------ VALIDAÇÃO

  String? _validateRequired(String? value, String fieldName) {
    if (value == null || value.trim().isEmpty) {
      return '$fieldName is required';
    }
    return null;
  }

  String? _validatePages(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Number of pages is required';
    }
    final pages = int.tryParse(value.trim());
    if (pages == null) return 'Enter a whole number';
    if (pages <= 0) return 'Must be greater than 0';
    if (pages > 50000) return 'That seems too many pages';
    return null;
  }

  // ------------------------------------------------------------ GRAVAR

  /// Monta o Book a partir dos campos (já validados).
  Book _buildBookFromForm({required String id, required String? coverUrl}) {
    final now = DateTime.now();

    // Ao editar, mantém a data de criação e o progresso de leitura.
    // (Não usamos copyWith porque ele não consegue pôr a capa a null
    // quando o utilizador a remove.)
    final existing = widget.book;
    return Book(
      id: id,
      title: _titleController.text.trim(),
      author: _authorController.text.trim(),
      genre: _genre,
      pages: int.parse(_pagesController.text.trim()),
      currentPage: existing?.currentPage ?? 0,
      status: _status,
      rating: _rating,
      notes: _notesController.text.trim(),
      coverUrl: coverUrl,
      isbn: _isbn,
      workKey: _workKey,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );
  }

  // ------------------------------------------------------- OPEN LIBRARY

  /// Copia os dados de um livro da Open Library para o formulário.
  /// Usado pela pesquisa, pelas sugestões e pelo código de barras.
  /// Quem chama é que faz o setState (no initState não se pode).
  void _applyOpenLibraryBook(OpenLibraryBook result) {
    _titleController.text = result.title;
    if (result.authorText.isNotEmpty) {
      _authorController.text = result.authorText;
    }
    // Se a Open Library não souber as páginas, mantém o que já estava
    if (result.pages != null && result.pages! > 0) {
      _pagesController.text = result.pages.toString();
    }
    final olCover = result.coverUrl(size: 'L');
    if (olCover != null) {
      _coverUrl = olCover;
      _pickedCover = null; // a capa da Open Library substitui a foto
    }
    _workKey = result.workKey ?? _workKey;
    _isbn = result.isbn ?? _isbn;
  }

  /// Abre a pesquisa da Open Library e preenche o formulário
  /// com o livro escolhido.
  Future<void> _searchOpenLibrary() async {
    final initialQuery = [
      _titleController.text.trim(),
      _authorController.text.trim(),
    ].where((text) => text.isNotEmpty).join(' ');

    final result = await Navigator.push<OpenLibraryBook>(
      context,
      MaterialPageRoute(
        builder: (_) => BookSearchScreen(initialQuery: initialQuery),
      ),
    );
    if (result == null || !mounted) return;

    setState(() => _applyOpenLibraryBook(result));

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Details filled in. Check them and pick a genre.'),
      ),
    );
  }

  /// Lê o código de barras com a câmara e preenche o formulário
  /// com o livro desse ISBN (endpoint /isbn da Open Library).
  Future<void> _scanBarcode() async {
    final isbn = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );
    if (isbn == null || !mounted) return;

    setState(() => _isLookingUp = true);
    try {
      final result = await _api.findByIsbn(isbn);
      if (!mounted) return;

      if (result == null) {
        // Não está na Open Library: guarda o ISBN e o resto é à mão
        setState(() => _isbn = isbn);
        showSnack(context, 'No book found for ISBN $isbn. Fill in the details.');
      } else {
        setState(() => _applyOpenLibraryBook(result));
        showSnack(context, 'Found "${result.title}". Check the details.');
      }
    } on OpenLibraryException catch (e) {
      if (!mounted) return;
      showSnack(context, e.message, isError: true);
    } finally {
      if (mounted) setState(() => _isLookingUp = false);
    }
  }

  // ------------------------------------------------------------ FOTO

  /// Pergunta se quer tirar uma foto ou escolher da galeria.
  Future<void> _chooseCoverPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    try {
      // Compressão antes de enviar: reduz o tamanho e a qualidade do JPEG.
      // Uma foto de 4 MB fica normalmente com 100–300 KB.
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1000,
        maxHeight: 1500,
        imageQuality: 75,
      );
      if (picked == null || !mounted) return; // cancelou

      setState(() => _pickedCover = File(picked.path));
    } on PlatformException catch (e) {
      // Ex.: camera_access_denied quando a permissão é recusada
      debugPrint('Image picker error [${e.code}]: ${e.message}');
      if (!mounted) return;
      showSnack(
        context,
        e.code == 'camera_access_denied'
            ? 'Camera permission was denied. Allow it in the phone settings.'
            : 'Could not get the photo. Please try again.',
        isError: true,
      );
    }
  }

  void _removeCover() {
    setState(() {
      _coverUrl = null;
      _pickedCover = null;
    });
  }

  // ------------------------------------------------------------ GRAVAR

  Future<void> _save() async {
    // Fecha o teclado e mostra os erros de validação, se houver
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    if (_isEditing) {
      final confirmed = await showConfirmDialog(
        context,
        title: 'Save changes?',
        message: 'The changes to this book will be saved to your library.',
        confirmLabel: 'Save',
      );
      if (!confirmed || !mounted) return;
    }

    // Guardados antes do await: depois dele o context pode já não ser válido
    final provider = context.read<BooksProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    setState(() => _isSaving = true);

    // Um livro novo precisa já de id, para a foto ir para a pasta dele
    final bookId = widget.book?.id ?? provider.newBookId();
    String? coverUrl = _coverUrl;
    String? uploadedUrl; // para apagar se a gravação falhar depois

    try {
      // 1. Enviar a foto, se houver uma nova
      final photo = _pickedCover;
      if (photo != null) {
        setState(() => _uploadProgress = 0);
        uploadedUrl = await provider.uploadCover(
          bookId,
          photo,
          onProgress: (progress) {
            if (mounted) setState(() => _uploadProgress = progress);
          },
        );
        coverUrl = uploadedUrl;
      }

      // 2. Gravar o livro no Firestore
      final book = _buildBookFromForm(id: bookId, coverUrl: coverUrl);
      if (_isEditing) {
        await provider.updateBook(book);
      } else {
        await provider.addBook(book);
      }

      // 3. Limpeza: a foto antiga do Storage deixou de ser usada
      final oldCover = widget.book?.coverUrl;
      if (oldCover != null && oldCover != coverUrl) {
        await provider.deleteImage(oldCover);
      }

      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _isEditing ? 'Changes saved' : '"${book.title}" added to library',
          ),
        ),
      );
      navigator.pop(book);
    } on StorageException catch (e) {
      // O envio da foto falhou: nada foi gravado
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _uploadProgress = null;
      });
      await showErrorDialog(context, e.message);
    } on BookServiceException catch (e) {
      if (e.isOffline) {
        // Sem rede a escrita fica guardada no telemóvel e sincroniza depois,
        // por isso fechamos o ecrã na mesma, só com um aviso.
        messenger.showSnackBar(SnackBar(content: Text(e.message)));
        navigator.pop();
        return;
      }
      // A foto foi enviada mas o livro não foi gravado: não deixar órfã
      if (uploadedUrl != null) await provider.deleteImage(uploadedUrl);
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _uploadProgress = null;
      });
      await showErrorDialog(context, e.message);
    }
  }

  // ------------------------------------------------------------ SAIR

  /// Há alterações por gravar em relação ao estado inicial?
  bool _hasUnsavedChanges() {
    // Um livro sugerido ainda não foi gravado: sair seria perdê-lo
    if (widget.prefill != null && !_isEditing) return true;

    final book = widget.book;
    return _titleController.text.trim() != (book?.title ?? '') ||
        _authorController.text.trim() != (book?.author ?? '') ||
        _pagesController.text.trim() !=
            (book != null && book.pages > 0 ? book.pages.toString() : '') ||
        _notesController.text.trim() != (book?.notes ?? '') ||
        _genre != _initialGenre ||
        _status != (book?.status ?? ReadingStatus.wantToRead) ||
        _rating != (book?.rating ?? 0) ||
        _coverUrl != book?.coverUrl ||
        _pickedCover != null;
  }

  /// Chamado no botão de voltar / Cancel: pede confirmação se houver
  /// alterações, para o utilizador não as perder sem querer.
  Future<void> _handleExit() async {
    if (_isSaving) return;

    if (!_hasUnsavedChanges()) {
      Navigator.pop(context);
      return;
    }

    final discard = await showConfirmDialog(
      context,
      title: 'Discard changes?',
      message: 'Your changes have not been saved.',
      confirmLabel: 'Discard',
      isDestructive: true,
    );
    if (discard && mounted) Navigator.pop(context);
  }

  // ------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Bloqueia o "voltar" automático; quem decide é o _handleExit
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleExit();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(_isEditing ? 'Edit book' : 'Add book')),
        body: SafeArea(
          child: Center(
            // Em tablets o formulário não estica de ponta a ponta
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _buildCoverCard(),
                    const SizedBox(height: 16),
                    _buildTextFields(),
                    const SizedBox(height: 16),
                    _buildDropdowns(),
                    const SizedBox(height: 16),
                    _buildRating(),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _notesController,
                      enabled: !_isSaving,
                      decoration: const InputDecoration(
                        labelText: 'Personal notes (optional)',
                        alignLabelWithHint: true,
                      ),
                      minLines: 3,
                      maxLines: 6,
                      maxLength: 1000,
                      textCapitalization: TextCapitalization.sentences,
                    ),
                    const SizedBox(height: 16),
                    if (_uploadProgress != null) ...[
                      _buildUploadProgress(),
                      const SizedBox(height: 16),
                    ],
                    _buildActions(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Capa atual + botões para pesquisar, ler o código de barras e fotografar.
  Widget _buildCoverCard() {
    final theme = Theme.of(context);
    final busy = _isSaving || _isLookingUp;
    final hasCover = _coverUrl != null || _pickedCover != null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Foto escolhida (ainda no telemóvel) ou capa com URL
            _pickedCover != null
                ? ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.file(
                _pickedCover!,
                width: 56,
                height: 84,
                fit: BoxFit.cover,
              ),
            )
                : BookCover(url: _coverUrl),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Book details and cover',
                      style: theme.textTheme.titleSmall),
                  const SizedBox(height: 2),
                  Text(
                    'Search Open Library, scan the barcode, '
                        'or take a photo of the cover.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      OutlinedButton.icon(
                        onPressed: busy ? null : _searchOpenLibrary,
                        icon: const Icon(Icons.travel_explore),
                        label: const Text('Search'),
                      ),
                      OutlinedButton.icon(
                        onPressed: busy ? null : _scanBarcode,
                        icon: _isLookingUp
                            ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                            : const Icon(Icons.qr_code_scanner),
                        label: const Text('Scan'),
                      ),
                      OutlinedButton.icon(
                        onPressed: busy ? null : _chooseCoverPhoto,
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: const Text('Photo'),
                      ),
                      if (hasCover)
                        TextButton(
                          onPressed: busy ? null : _removeCover,
                          child: const Text('Remove cover'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Barra de progresso enquanto a foto é enviada para o Storage.
  Widget _buildUploadProgress() {
    final progress = _uploadProgress ?? 0;
    final percent = (progress * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Uploading cover… $percent%'),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(value: progress, minHeight: 8),
        ),
      ],
    );
  }

  Widget _buildTextFields() {
    return Column(
      children: [
        TextFormField(
          controller: _titleController,
          enabled: !_isSaving,
          decoration: const InputDecoration(labelText: 'Title *'),
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          maxLength: 200,
          validator: (value) => _validateRequired(value, 'Title'),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: _authorController,
          enabled: !_isSaving,
          decoration: const InputDecoration(labelText: 'Author *'),
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          maxLength: 120,
          validator: (value) => _validateRequired(value, 'Author'),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: _pagesController,
          enabled: !_isSaving,
          decoration: const InputDecoration(labelText: 'Pages *'),
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          validator: _validatePages,
        ),
      ],
    );
  }

  Widget _buildDropdowns() {
    return Column(
      children: [
        DropdownButtonFormField<String>(
          initialValue: _genre,
          decoration: const InputDecoration(labelText: 'Genre'),
          items: [
            for (final genre in kGenres)
              DropdownMenuItem(value: genre, child: Text(genre)),
          ],
          onChanged: _isSaving
              ? null
              : (value) => setState(() => _genre = value ?? 'Other'),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<ReadingStatus>(
          initialValue: _status,
          decoration: const InputDecoration(labelText: 'Reading status'),
          items: [
            for (final status in ReadingStatus.values)
              DropdownMenuItem(
                value: status,
                child: Row(
                  children: [
                    Icon(status.icon, size: 18, color: status.color),
                    const SizedBox(width: 8),
                    Text(status.label),
                  ],
                ),
              ),
          ],
          onChanged: _isSaving
              ? null
              : (value) =>
              setState(() => _status = value ?? ReadingStatus.wantToRead),
        ),
      ],
    );
  }

  Widget _buildRating() {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Your rating', style: theme.textTheme.labelLarge),
        Row(
          children: [
            RatingSelector(
              rating: _rating,
              onChanged: (value) {
                if (!_isSaving) setState(() => _rating = value);
              },
            ),
            const SizedBox(width: 8),
            Text(
              _rating == 0 ? 'No rating' : '$_rating / 5',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildActions() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: _isSaving ? null : _handleExit,
            child: const Text('Cancel'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.icon(
            onPressed: _isSaving ? null : _save,
            icon: _isSaving
                ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
                : const Icon(Icons.save),
            label: Text(_isEditing ? 'Save changes' : 'Add book'),
          ),
        ),
      ],
    );
  }
}