class LibraryImportReport {
  int moviesWatched = 0;
  int episodesWatched = 0;
  int watchlisted = 0;
  int rated = 0;
  int skipped = 0;
  int existing = 0;
  String source = 'auto';

  bool refreshPending = false;
  int unconfirmed = 0;

  bool get needsReview =>
      refreshPending ||
      unconfirmed > 0 ||
      moviesWatched + episodesWatched + watchlisted + rated + existing == 0;

  String get summary {
    final changes = [
      if (moviesWatched > 0)
        '$moviesWatched ${moviesWatched == 1 ? 'movie' : 'movies'} watched',
      if (episodesWatched > 0)
        '$episodesWatched ${episodesWatched == 1 ? 'episode' : 'episodes'} watched',
      if (watchlisted > 0) '$watchlisted added to your watchlist',
      if (rated > 0) '$rated rated',
      if (existing > 0) '$existing already in your library',
      if (skipped > 0) '$skipped skipped',
    ];
    return [
      if (changes.isNotEmpty)
        changes.join(' · ')
      else if (unconfirmed == 0)
        'No supported entries found. Check the export format.',
      if (unconfirmed > 0)
        'Couldn’t confirm $unconfirmed ${unconfirmed == 1 ? 'entry' : 'entries'}. Check your library before importing again.',
      if (refreshPending)
        'Your library couldn’t refresh. Check it again when you’re connected.',
    ].join('\n');
  }
}
