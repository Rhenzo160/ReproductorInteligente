import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:io';
import 'dart:async';
import 'dart:math';

class CustomColors {
  static const background = Color(0xFF0D0D0D);
  static const primary = Color(0xFF1565C0);
  static const secondary = Color(0xFF03FD0F);
  static const playAction = Color(0xFFD401FA);
}

void main() => runApp(const MyMusicPlayer());

class MyMusicPlayer extends StatelessWidget {
  const MyMusicPlayer({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: CustomColors.background,
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final AudioPlayer _player = AudioPlayer();
  List<String> _folders = [];
  List<FileSystemEntity> _allSongs = [];
  List<FileSystemEntity> _filteredSongs = [];
  Set<String> _favorites = {};
  String? _selectedFolder;

  String _currentTitle = "Nada sonando";
  List<Map<String, dynamic>> _lyrics = [];
  int _currentLyricIndex = -1;
  bool _isShuffle = false;
  bool _isSearchVisible = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initApp());
    _player.positionStream.listen((pos) => _updateLyrics(pos));
  }

  Future<void> _initApp() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _folders = prefs.getStringList('saved_folders') ?? [];
      _favorites = (prefs.getStringList('favorites') ?? []).toSet();
      _selectedFolder = _folders.isNotEmpty ? _folders.first : null;
    });
    if (Platform.isAndroid) {
      await [Permission.storage, Permission.audio].request();
    }
    if (_folders.isNotEmpty) await _scanAllFolders();
  }

  void _updateLyrics(Duration pos) {
    int index = _lyrics.lastIndexWhere((l) => l['time'] <= pos);
    if (index != _currentLyricIndex && index != -1) {
      setState(() => _currentLyricIndex = index);
    }
  }

  Future<void> _scanAllFolders() async {
    List<FileSystemEntity> allSongs = [];
    for (String folder in _folders) {
      try {
        final dir = Directory(folder);
        if (await dir.exists()) {
          final entities = await dir.list().toList();
          allSongs.addAll(
            entities
                .where((e) => e.path.toLowerCase().endsWith('.mp3'))
                .toList(),
          );
        }
      } catch (e) {
        debugPrint("Error al escanear carpeta $folder: $e");
      }
    }
    setState(() {
      _allSongs = allSongs;
      _filteredSongs = List.from(_allSongs);
    });
  }

  Future<void> _scanFolder(String path) async {
    try {
      final dir = Directory(path);
      if (await dir.exists()) {
        final entities = await dir.list().toList();
        setState(() {
          _selectedFolder = path;
          _allSongs = entities
              .where((e) => e.path.toLowerCase().endsWith('.mp3'))
              .toList();
          _filteredSongs = List.from(_allSongs);
        });
      }
    } catch (e) {
      debugPrint("Error al escanear: $e");
    }
  }

  Future<void> _parseLrc(String audioPath) async {
    final lrcFile = File(audioPath.replaceAll(RegExp(r'\.mp3$'), '.lrc'));
    if (await lrcFile.exists()) {
      final content = await lrcFile.readAsLines();
      final regExp = RegExp(r'\[(\d+):(\d+\.?\d*)\](.*)');
      List<Map<String, dynamic>> temp = [];
      for (var line in content) {
        final match = regExp.firstMatch(line);
        if (match != null) {
          final min = int.parse(match.group(1)!);
          final sec = double.parse(match.group(2)!);
          final duration = Duration(
            milliseconds: (min * 60000 + sec * 1000).toInt(),
          );
          temp.add({'time': duration, 'text': match.group(3)!.trim()});
        }
      }
      setState(() => _lyrics = temp);
    } else {
      setState(() {
        _lyrics = [
          {'time': Duration.zero, 'text': 'Sin letra disponible'},
        ];
        _currentLyricIndex = 0;
      });
    }
  }

  void _playWeightedRandom() {
    if (_allSongs.isEmpty) return;
    List<FileSystemEntity> weightedPool = [];
    for (var song in _allSongs) {
      weightedPool.add(song);
      if (_favorites.contains(song.path)) {
        // Los favoritos tienen 5 veces más probabilidad de salir
        for (int i = 0; i < 4; i++) {
          weightedPool.add(song);
        }
      }
    }
    _playSong(weightedPool[Random().nextInt(weightedPool.length)]);
  }

  void _playSong(FileSystemEntity file) async {
    try {
      await _player.setFilePath(file.path);
      _player.play();
      _parseLrc(file.path);
      setState(() {
        _currentTitle = file.path.split(Platform.pathSeparator).last;
        _currentLyricIndex = -1;
      });
    } catch (e) {
      debugPrint("Error al reproducir: $e");
    }
  }

  void _toggleFavorite(String path) async {
    setState(() {
      _favorites.contains(path)
          ? _favorites.remove(path)
          : _favorites.add(path);
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('favorites', _favorites.toList());
  }

  void _removeFolder(String path) async {
    setState(() {
      _folders.remove(path);
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('saved_folders', _folders);
    if (_folders.isNotEmpty) {
      await _scanAllFolders();
    } else {
      setState(() {
        _allSongs.clear();
        _filteredSongs.clear();
        _selectedFolder = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Reproductor Pro"),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () =>
                setState(() => _isSearchVisible = !_isSearchVisible),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.settings, color: CustomColors.secondary),
            onSelected: (val) async {
              if (val == 'add') {
                String? path = await FilePicker.getDirectoryPath();
                if (path != null && !_folders.contains(path)) {
                  setState(() => _folders.add(path));
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setStringList('saved_folders', _folders);
                  await _scanAllFolders();
                }
              }
            },
            itemBuilder: (ctx) => [
              const PopupMenuItem(value: 'add', child: Text("Añadir Carpeta")),
              const PopupMenuDivider(),
              ..._folders.map(
                (f) => PopupMenuItem(
                  value: 'none',
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          f.split(Platform.pathSeparator).last,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.delete_forever,
                          color: Colors.red,
                        ),
                        onPressed: () => _removeFolder(f),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              if (_isSearchVisible)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: "Buscar canción...",
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (v) => setState(
                      () => _filteredSongs = _allSongs
                          .where(
                            (s) =>
                                s.path.toLowerCase().contains(v.toLowerCase()),
                          )
                          .toList(),
                    ),
                  ),
                ),
              if (_folders.isNotEmpty)
                SizedBox(
                  height: 50,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: ActionChip(
                          label: const Text("Todas"),
                          backgroundColor: _selectedFolder == null
                              ? CustomColors.primary
                              : CustomColors.primary.withValues(alpha: 0.2),
                          onPressed: () async {
                            setState(() => _selectedFolder = null);
                            await _scanAllFolders();
                          },
                        ),
                      ),
                      ..._folders.map(
                        (folder) => Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: ActionChip(
                            label: Text(
                              folder.split(Platform.pathSeparator).last,
                            ),
                            backgroundColor: _selectedFolder == folder
                                ? CustomColors.primary
                                : CustomColors.primary.withValues(alpha: 0.2),
                            onPressed: () => _scanFolder(folder),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.only(bottom: 130),
                  itemCount: _filteredSongs.length,
                  itemBuilder: (ctx, i) => ListTile(
                    leading: const Icon(
                      Icons.music_note,
                      color: CustomColors.primary,
                    ),
                    title: Text(
                      _filteredSongs[i].path.split(Platform.pathSeparator).last,
                      style: const TextStyle(fontSize: 14),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: IconButton(
                      icon: Icon(
                        _favorites.contains(_filteredSongs[i].path)
                            ? Icons.favorite
                            : Icons.favorite_border,
                        color: Colors.red,
                      ),
                      onPressed: () => _toggleFavorite(_filteredSongs[i].path),
                    ),
                    onTap: () => _playSong(_filteredSongs[i]),
                  ),
                ),
              ),
            ],
          ),
          _buildPlayerPanel(),
        ],
      ),
    );
  }

  Widget _buildPlayerPanel() {
    return DraggableScrollableSheet(
      initialChildSize: 0.18,
      minChildSize: 0.18,
      maxChildSize: 0.95,
      builder: (ctx, scrollController) => Container(
        decoration: BoxDecoration(
          color: const Color(0xFF121212),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
          boxShadow: [
            BoxShadow(color: Colors.black.withAlpha(180), blurRadius: 15),
          ],
        ),
        child: SingleChildScrollView(
          controller: scrollController,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),

              // BARRA DE TIEMPO Y PROGRESO
              StreamBuilder<Duration>(
                stream: _player.positionStream,
                builder: (context, snapshot) {
                  final position = snapshot.data ?? Duration.zero;
                  final duration = _player.duration ?? Duration.zero;
                  return Column(
                    children: [
                      Slider(
                        activeColor: CustomColors.playAction,
                        inactiveColor: Colors.white10,
                        value: position.inMilliseconds.toDouble().clamp(
                          0,
                          duration.inMilliseconds.toDouble(),
                        ),
                        max: duration.inMilliseconds.toDouble() > 0
                            ? duration.inMilliseconds.toDouble()
                            : 1.0,
                        onChanged: (v) =>
                            _player.seek(Duration(milliseconds: v.toInt())),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 25),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              "${position.inMinutes}:${(position.inSeconds % 60).toString().padLeft(2, '0')}",
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.white54,
                              ),
                            ),
                            Text(
                              "${duration.inMinutes}:${(duration.inSeconds % 60).toString().padLeft(2, '0')}",
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.white54,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),

              ListTile(
                title: Text(
                  _currentTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  _isShuffle
                      ? "Probabilidad de Favoritos: Alta"
                      : "Modo Normal",
                ),
                trailing: IconButton(
                  icon: Icon(
                    _isShuffle ? Icons.shuffle : Icons.shuffle_outlined,
                    color: _isShuffle ? CustomColors.secondary : Colors.white38,
                  ),
                  onPressed: () => setState(() => _isShuffle = !_isShuffle),
                ),
              ),

              // LETRAS SINCRONIZADAS (DINÁMICAS)
              Container(
                height: 250,
                margin: const EdgeInsets.symmetric(vertical: 10),
                child: ListView.builder(
                  itemCount: _lyrics.length,
                  itemBuilder: (ctx, i) {
                    final isCurrent = i == _currentLyricIndex;
                    return AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 250),
                      style: TextStyle(
                        fontSize: isCurrent ? 24 : 16,
                        color: isCurrent
                            ? CustomColors.secondary
                            : Colors.white12,
                        fontWeight: isCurrent
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 20,
                        ),
                        child: Text(
                          _lyrics[i]['text'],
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  },
                ),
              ),

              // CONTROLES DE REPRODUCCIÓN
              FittedBox(
                child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    icon: const Icon(Icons.skip_previous, size: 45),
                    onPressed: () {},
                  ),
                  StreamBuilder<PlayerState>(
                    stream: _player.playerStateStream,
                    builder: (context, snapshot) {
                      final isPlaying = snapshot.data?.playing ?? false;
                      return IconButton(
                        icon: Icon(
                          isPlaying
                              ? Icons.pause_circle_filled
                              : Icons.play_circle_filled,
                          size: 85,
                          color: CustomColors.playAction,
                        ),
                        onPressed: () =>
                            isPlaying ? _player.pause() : _player.play(),
                      );
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.skip_next, size: 45),
                    onPressed: _isShuffle ? _playWeightedRandom : () {},
                  ),
                ],
              ),
              ),
              const SizedBox(height: 60),
            ],
          ),
        ),
      ),
    );
  }
}
