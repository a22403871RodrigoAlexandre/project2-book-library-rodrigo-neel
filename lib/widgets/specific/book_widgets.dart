import 'package:flutter/material.dart';

import '../../models/book.dart';

/// Cor e ícone de cada estado, usados em toda a app para ficar consistente.
extension ReadingStatusStyle on ReadingStatus {
  Color get color {
    switch (this) {
      case ReadingStatus.wantToRead:
        return Colors.blueGrey;
      case ReadingStatus.reading:
        return Colors.orange;
      case ReadingStatus.completed:
        return Colors.green;
    }
  }

  IconData get icon {
    switch (this) {
      case ReadingStatus.wantToRead:
        return Icons.bookmark_border;
      case ReadingStatus.reading:
        return Icons.auto_stories;
      case ReadingStatus.completed:
        return Icons.check_circle;
    }
  }
}

/// Capa do livro. Se não houver imagem (ou falhar a carregar), mostra um ícone.
class BookCover extends StatelessWidget {
  const BookCover({super.key, this.url, this.width = 56, this.height = 84});

  final String? url;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Icon(
        Icons.menu_book,
        size: width * 0.5,
        color: Theme.of(context).colorScheme.outline,
      ),
    );

    if (url == null || url!.isEmpty) return placeholder;

    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Image.network(
        url!,
        width: width,
        height: height,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => placeholder,
      ),
    );
  }
}

/// Etiqueta colorida com o estado de leitura.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status});

  final ReadingStatus status;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: status.color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(status.icon, size: 14, color: status.color),
          const SizedBox(width: 4),
          Text(
            status.label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: status.color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Estrelas de rating editáveis (usado no formulário).
/// Tocar na estrela que já está selecionada limpa o rating (volta a 0).
class RatingSelector extends StatelessWidget {
  const RatingSelector({
    super.key,
    required this.rating,
    required this.onChanged,
  });

  final int rating;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(5, (index) {
        final starValue = index + 1;
        return IconButton(
          tooltip: '$starValue star${starValue > 1 ? 's' : ''}',
          icon: Icon(
            starValue <= rating ? Icons.star : Icons.star_border,
            color: Colors.amber,
          ),
          onPressed: () => onChanged(starValue == rating ? 0 : starValue),
        );
      }),
    );
  }
}

/// Estrelas de rating (só leitura). 0 = sem rating.
class RatingStars extends StatelessWidget {
  const RatingStars({super.key, required this.rating, this.size = 18});

  final int rating;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(
        5,
        (index) => Icon(
          index < rating ? Icons.star : Icons.star_border,
          size: size,
          color: Colors.amber,
        ),
      ),
    );
  }
}

/// Mensagem centrada com ícone, usada para estados vazios e de erro.
class MessageView extends StatelessWidget {
  const MessageView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: theme.colorScheme.outline),
            const SizedBox(height: 16),
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
