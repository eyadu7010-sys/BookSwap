class Book {
  final String key, title, author;
  final int? year, cover;
  const Book(this.key, this.title, this.author, {this.year, this.cover});
  factory Book.fromJson(Map<String, dynamic> json) => Book(
    json['key'] as String,
    json['title'] as String,
    (json['author_name'] as List?)?.whereType<String>().join(', ') ?? 'Unknown author',
    year: json['first_publish_year'] as int?,
    cover: json['cover_i'] as int?,
  );
}

class Listing {
  final String id,
      owner,
      title,
      book,
      wants,
      wantedTitle,
      condition,
      photo,
      status,
      name,
      reservedBy;
  const Listing(
    this.id,
    this.owner,
    this.title,
    this.book,
    this.wants,
    this.wantedTitle,
    this.condition,
    this.photo,
    this.status,
    this.name, [
    this.reservedBy = '',
  ]);
  factory Listing.fromJson(String id, Map<String, dynamic> d) => Listing(
    id,
    d['owner'],
    d['title'],
    d['book'],
    d['wants'],
    d['wantedTitle'],
    d['condition'],
    d['photo'],
    d['status'],
    d['name'],
    d['reservedBy'] ?? '',
  );
}

// A participant gives one physical copy and receives their requested catalog work.
List<List<Listing>> cyclesFor(String uid, Iterable<Listing> listings) {
  final byBook = <String, List<Listing>>{};
  final open = listings.where((l) => l.status == 'open');
  for (final l in open) {
    (byBook[l.book] ??= []).add(l);
  }
  final cycles = <List<Listing>>[];
  for (final a in open.where((l) => l.owner == uid)) {
    for (final b in byBook[a.wants] ?? <Listing>[]) {
      if (b.owner == uid) continue;
      for (final c in byBook[b.wants] ?? <Listing>[]) {
        if (c.owner != uid && c.owner != b.owner && c.wants == a.book) cycles.add([a, b, c]);
      }
    }
  }
  return cycles;
}
