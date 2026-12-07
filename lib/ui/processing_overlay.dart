import 'package:flutter/material.dart';
import '../services/background_processing_service.dart';

/// A single status line for an in-progress save. A save that fails stays here,
/// with Retry and Dismiss, until the user acts. It hides when the service
/// emits null, after a success.
class ProcessingOverlay extends StatelessWidget {
  const ProcessingOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<ProcessingState?>(
      stream: BackgroundProcessingService().progressStream,
      builder: (context, snapshot) {
        final state = snapshot.data;
        if (state == null) return const SizedBox.shrink();

        final colors = Theme.of(context).colorScheme;
        final text = state.isError ? colors.onErrorContainer : colors.onInverseSurface;
        final theme = Theme.of(context).textTheme;
        final bg = BackgroundProcessingService();
        return Positioned(
          left: 16,
          right: state.isError ? 16 : 88,
          bottom: 16,
          child: SafeArea(
            child: Semantics(
              liveRegion: true,
              child: Material(
                elevation: 3,
                borderRadius: BorderRadius.circular(12),
                color: state.isError ? colors.errorContainer : colors.inverseSurface,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      if (state.showProgress) ...[
                        SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: text)),
                        const SizedBox(width: 12),
                      ],
                      if (state.isError) ...[Icon(Icons.error_outline, color: text), const SizedBox(width: 12)],
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(state.title, style: theme.titleSmall?.copyWith(color: text)),
                            if (state.content.isNotEmpty)
                              Text(
                                state.content,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: theme.bodySmall?.copyWith(color: text),
                              ),
                          ],
                        ),
                      ),
                      if (state.isError) ...[
                        if (state.onRetry != null)
                          TextButton(
                            style: TextButton.styleFrom(foregroundColor: text),
                            onPressed: () {
                              bg.dismiss();
                              state.onRetry!();
                            },
                            child: const Text('Retry'),
                          ),
                        IconButton(tooltip: 'Dismiss', icon: Icon(Icons.close, color: text), onPressed: bg.dismiss),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
