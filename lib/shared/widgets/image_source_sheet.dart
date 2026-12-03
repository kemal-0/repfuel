import 'dart:async';
import 'dart:convert';

import 'package:custom_tracker/shared/data/food_images.dart';
import 'package:custom_tracker/shared/data/settings_store.dart';
import 'package:custom_tracker/shared/ai/ai_client.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

enum _Source { camera, gallery, unsplash, remove }

const removedPhoto = '';

Future<String?> pickFoodImage(
  BuildContext context, {
  String query = '',
  bool removable = false,
}) async {
  final hasKey =
      (await SettingsStore.instance.unsplashKey())?.isNotEmpty == true;
  if (!context.mounted) return null;
  final source = await showModalBottomSheet<_Source>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Camera'),
            onTap: () => Navigator.of(context).pop(_Source.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Gallery'),
            onTap: () => Navigator.of(context).pop(_Source.gallery),
          ),
          ListTile(
            leading: const Icon(Icons.image_search),
            title: const Text('Search Unsplash'),
            subtitle: hasKey
                ? null
                : const Text('Add an Unsplash access key in Profile first'),
            enabled: hasKey,
            onTap: () => Navigator.of(context).pop(_Source.unsplash),
          ),
          if (removable)
            ListTile(
              leading: const Icon(Icons.hide_image_outlined),
              title: const Text('Remove photo'),
              onTap: () => Navigator.of(context).pop(_Source.remove),
            ),
        ],
      ),
    ),
  );
  if (source == null || !context.mounted) return null;
  if (source == _Source.remove) return removedPhoto;
  if (source == _Source.unsplash) {
    return Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => UnsplashPickerPage(query: query)),
    );
  }
  try {
    final picked = await ImagePicker().pickImage(
      source: source == _Source.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      maxWidth: 600,
      imageQuality: 80,
    );
    if (picked == null) return null;
    return await FoodImages.save(await picked.readAsBytes());
  } catch (_) {
    return null;
  }
}

class UnsplashPhoto {
  const UnsplashPhoto({
    required this.thumb,
    required this.small,
    required this.downloadLocation,
    required this.author,
  });

  final String thumb;
  final String small;
  final String downloadLocation;
  final String author;

  static UnsplashPhoto? fromJson(Object? json) {
    if (json is! Map) return null;
    final urls = json['urls'];
    final links = json['links'];
    final user = json['user'];
    if (urls is! Map || links is! Map) return null;
    final thumb = urls['thumb'] as String?;
    final small = urls['small'] as String?;
    final download = links['download_location'] as String?;
    if (thumb == null || small == null || download == null) return null;
    return UnsplashPhoto(
      thumb: thumb,
      small: small,
      downloadLocation: download,
      author: user is Map ? (user['name'] as String? ?? '') : '',
    );
  }
}

class Unsplash {
  const Unsplash(this.key);

  final String key;

  Map<String, String> get _headers => {
    'Authorization': 'Client-ID $key',
    'Accept-Version': 'v1',
  };

  static Future<KeyCheck> Function(String key) check = _check;

  static Future<KeyCheck> _check(String key) async {
    try {
      final response = await http
          .get(
            Uri.https('api.unsplash.com', '/photos', {'per_page': '1'}),
            headers: Unsplash(key)._headers,
          )
          .timeout(const Duration(seconds: 20));
      return switch (response.statusCode) {
        200 || 403 => KeyCheck.valid,
        401 => KeyCheck.invalid,
        _ => KeyCheck.unreachable,
      };
    } catch (_) {
      return KeyCheck.unreachable;
    }
  }

  Future<List<UnsplashPhoto>> search(String query) async {
    final uri = Uri.https('api.unsplash.com', '/search/photos', {
      'query': query,
      'per_page': '18',
      'content_filter': 'high',
    });
    final response = await http
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 20));
    if (response.statusCode == 401) {
      throw Exception('Unsplash rejected the access key.');
    }
    if (response.statusCode != 200) {
      throw Exception('Unsplash returned an error (${response.statusCode}).');
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    final results = body is Map ? body['results'] : null;
    if (results is! List) return const [];
    return [for (final item in results) ?UnsplashPhoto.fromJson(item)];
  }

  Future<String> download(UnsplashPhoto photo) async {
    unawaited(
      http
          .get(Uri.parse(photo.downloadLocation), headers: _headers)
          .then((_) {}, onError: (_) {}),
    );
    final response = await http
        .get(Uri.parse(photo.small))
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw Exception('Could not download the photo.');
    }
    return FoodImages.save(response.bodyBytes);
  }
}

class UnsplashPickerPage extends StatefulWidget {
  const UnsplashPickerPage({super.key, required this.query});

  final String query;

  @override
  State<UnsplashPickerPage> createState() => _UnsplashPickerPageState();
}

class _UnsplashPickerPageState extends State<UnsplashPickerPage> {
  late final _query = TextEditingController(text: widget.query);
  List<UnsplashPhoto> _photos = const [];
  bool _loading = false;
  String? _error;
  Unsplash? _api;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final key = await SettingsStore.instance.unsplashKey();
    if (key == null || key.isEmpty) return;
    _api = Unsplash(key);
    if (_query.text.trim().isNotEmpty) await _search();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final api = _api;
    final query = _query.text.trim();
    if (api == null || query.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final photos = await api.search(query);
      if (!mounted) return;
      setState(() {
        _photos = photos;
        _loading = false;
        if (photos.isEmpty) _error = 'No photos found. Try another word.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _choose(UnsplashPhoto photo) async {
    setState(() => _loading = true);
    try {
      final name = await _api!.download(photo);
      if (mounted) Navigator.of(context).pop(name);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Unsplash photos')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _query,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                hintText: 'Search photos',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  onPressed: _search,
                  icon: const Icon(Icons.arrow_forward),
                ),
              ),
            ),
          ),
          if (_loading) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                _error!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(12),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
              ),
              itemCount: _photos.length,
              itemBuilder: (context, index) {
                final photo = _photos[index];
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _loading ? null : () => _choose(photo),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.network(photo.thumb, fit: BoxFit.cover),
                        Align(
                          alignment: Alignment.bottomLeft,
                          child: Container(
                            width: double.infinity,
                            color: Colors.black45,
                            padding: const EdgeInsets.all(3),
                            child: Text(
                              photo.author,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Photos from Unsplash',
              style: theme.textTheme.labelSmall,
            ),
          ),
        ],
      ),
    );
  }
}
