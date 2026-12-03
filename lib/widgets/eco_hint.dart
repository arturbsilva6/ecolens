import 'package:flutter/material.dart';

/// Texto de apoio curto: ícone pequeno e cor secundária do tema.
///
/// Usado abaixo de campos e botões, para avisos que não precisam de destaque.
class EcoHint extends StatelessWidget {
  const EcoHint({
    super.key,
    required this.message,
    this.icon = Icons.info_outline,
    this.padding = const EdgeInsets.fromLTRB(4, 6, 4, 0),
  });

  final String message;
  final IconData icon;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: muted?.color),
          const SizedBox(width: 6),
          Expanded(child: Text(message, style: muted)),
        ],
      ),
    );
  }
}
