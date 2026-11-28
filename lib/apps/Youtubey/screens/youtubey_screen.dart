import 'dart:async';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'dart:convert';
import 'package:file_selector/file_selector.dart';
import 'package:shared_preferences/shared_preferences.dart';

class YoutubeyScreen extends StatefulWidget {
  final VoidCallback onBackToHome;

  const YoutubeyScreen({super.key, required this.onBackToHome});

  @override
  State<YoutubeyScreen> createState() => _YoutubeyScreenState();
}

class _YoutubeyScreenState extends State<YoutubeyScreen> {
  final _urlController = TextEditingController();
  bool _downloading = false;
  String _status = '';
  double _progress = 0;
  bool _isAudio = false;
  Process? _process;
  String? _downloadDir; // null = default (app folder/Downloads)

  bool get _isWindows => Platform.isWindows;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final savedDir = prefs.getString('yt_download_dir');
    if (savedDir != null && mounted) {
      setState(() => _downloadDir = savedDir);
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    _process?.kill();
    super.dispose();
  }

  Future<String> _getYtdlpPath() async {
    return r'C:\mindpalace\bin\yt-dlp.exe';
  }

  Future<void> _pickFolder() async {
    final path = await getDirectoryPath(
      initialDirectory: _downloadDir ??
          '${File(Platform.resolvedExecutable).parent.path}\\Downloads',
      confirmButtonText: 'Select',
    );
    if (path != null) {
      setState(() => _downloadDir = path);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('yt_download_dir', path);
    }
  }

  Future<void> _download() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) return;

    await _ensureBinaries();

    setState(() {
      _downloading = true;
      _status = 'Starting...';
      _progress = 0;
    });

    try {
      final ytdlpPath = '${File(Platform.resolvedExecutable).parent.path}\\yt-dlp.exe';
      final appDir = File(Platform.resolvedExecutable).parent.path;
      final downloadDir = _downloadDir ?? '$appDir\\Downloads';

      // DEBUG: verify the file exists
      final ytdlpFile = File(ytdlpPath);
      if (!ytdlpFile.existsSync()) {
        setState(() {
          _status = 'yt-dlp.exe not found at:\n$ytdlpPath';
        });
        return;
      }

      Directory(downloadDir).createSync(recursive: true);

      final args = [
        '--newline',
        '--no-playlist',
        '-f', 'bestvideo[ext=mp4]+bestaudio[ext=m4a]/best[ext=mp4]/best',
        '--merge-output-format', 'mp4',
        '-o', '$downloadDir\\%(title)s.%(ext)s',
        if (_isAudio) ...['-x', '--audio-format', 'mp3'],
        url,
      ];

      final envPath = '$appDir;${Platform.environment['PATH'] ?? ''}';

      _process = await Process.start(ytdlpPath, args,
        workingDirectory: appDir,
        environment: {'PATH': envPath},
      );

      // Listen to BOTH stderr AND stdout
      _process!.stderr
        .transform(const Utf8Decoder())
        .transform(const LineSplitter())
        .listen((line) {
          if (!mounted) return;
          _updateStatus(line);
        });

      _process!.stdout
        .transform(const Utf8Decoder())
        .transform(const LineSplitter())
        .listen((line) {
          if (!mounted) return;
          _updateStatus(line);
        });

      final exitCode = await _process!.exitCode;

      if (!mounted) return;

      if (exitCode == 0) {
        setState(() {
          _status = 'Done! Saved to $downloadDir';
          _progress = 100;
        });
      } else {
        setState(() => _status = 'Failed (code $exitCode)');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = 'Error: $e');
    } finally {
      if (!mounted) return;
      setState(() => _downloading = false);
    }
  }

  Future<void> _ensureBinaries() async {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final ytdlp = File('$exeDir\\yt-dlp.exe');
    final ffmpeg = File('$exeDir\\ffmpeg.exe');

    if (ytdlp.existsSync() && ffmpeg.existsSync()) return;

    // Walk up from exe to project root:
    // Debug -> runner -> x64 -> windows -> build -> project root
    var dir = Directory(exeDir);
    for (int i = 0; i < 5; i++) {
      dir = dir.parent;
    }
    final sourceBin = '${dir.path}\\bin';

    if (!Directory(sourceBin).existsSync()) return;

    if (!ytdlp.existsSync()) {
      File('$sourceBin\\yt-dlp.exe').copySync('$exeDir\\yt-dlp.exe');
    }
    if (!ffmpeg.existsSync()) {
      File('$sourceBin\\ffmpeg.exe').copySync('$exeDir\\ffmpeg.exe');
    }
  }

  void _updateStatus(String line) {
    final regex = RegExp(r'\[download\]\s+([\d.]+)%');
    final match = regex.firstMatch(line);
    if (match != null) {
      setState(() {
        _progress = double.parse(match.group(1)!);
        _status = line.trim();
      });
    } else if (line.contains('Merging') || line.contains('Converting') ||
        line.contains('[info]') || line.contains('[ExtractAudio]') ||
        line.contains('Destination') || line.contains('ERROR')) {
      setState(() => _status = line.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF000000),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white, size: 20),
          onPressed: widget.onBackToHome,
        ),
        title: const Text('YT Downloader', style: TextStyle(color: Colors.white)),
      ),
      body: _isWindows ? _buildDownloader() : _buildNotSupported(),
    );
  }

  Widget _buildNotSupported() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.desktop_windows_outlined, color: Colors.white38, size: 64),
          SizedBox(height: 16),
          Text(
            'This app only works on computer',
            style: TextStyle(color: Colors.white54, fontSize: 16),
          ),
        ],
      ),
    );
  }

  Widget _buildDownloader() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _urlController,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Paste YouTube URL...',
              hintStyle: const TextStyle(color: Colors.white38),
              filled: true,
              fillColor: const Color(0xFF1C1C1E),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),

          const SizedBox(height: 16),

          Row(
            children: [
              Expanded(
                child: _typeButton(label: 'MP4', isAudio: false),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _typeButton(label: 'MP3', isAudio: true),
              ),
            ],
          ),

          const SizedBox(height: 24),

          InkWell(
            onTap: _pickFolder,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFF1C1C1E),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.folder_open, color: Colors.white54, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _downloadDir ?? '${File(Platform.resolvedExecutable).parent.path}\\Downloads',
                      style: const TextStyle(color: Colors.white70, fontSize: 13),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 24),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _downloading ? null : _download,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.cyanAccent,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _downloading
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.black,
                      ),
                    )
                  : const Text(
                      'Download',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
            ),
          ),

          const SizedBox(height: 24),

          if (_downloading || _progress > 0) ...[
            LinearProgressIndicator(
              value: _progress / 100,
              backgroundColor: const Color(0xFF1C1C1E),
              color: Colors.cyanAccent,
            ),
            const SizedBox(height: 8),
          ],

          if (_status.isNotEmpty)
            Text(
              _status,
              style: const TextStyle(color: Colors.white54, fontSize: 13),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
        ],
      ),
    );
  }

  Widget _typeButton({required String label, required bool isAudio}) {
    final isSelected = _isAudio == isAudio;
    return GestureDetector(
      onTap: () => setState(() => _isAudio = isAudio),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? Colors.cyanAccent : const Color(0xFF1C1C1E),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: isSelected ? Colors.black : Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
        ),
      ),
    );
  }
}