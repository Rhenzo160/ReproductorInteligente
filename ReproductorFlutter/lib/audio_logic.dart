import 'dart:io';
import 'package:just_audio/just_audio.dart';

class AudioLogic {
  final AudioPlayer player = AudioPlayer();

  // Escanea la carpeta seleccionada buscando archivos MP3
  Future<List<FileSystemEntity>> getMusicFromFolder(String folderPath) async {
    final dir = Directory(folderPath);
    if (await dir.exists()) {
      final List<FileSystemEntity> entities = await dir.list().toList();
      return entities.where((file) => file.path.endsWith('.mp3')).toList();
    }
    return [];
  }

  // Busca el archivo de letra (.lrc) con el mismo nombre que el audio
  Future<String?> tryLoadLrc(String audioPath) async {
    final lrcPath = audioPath.replaceAll(RegExp(r'\.mp3$'), '.lrc');
    final file = File(lrcPath);
    if (await file.exists()) {
      return await file.readAsString();
    }
    return null;
  }
}