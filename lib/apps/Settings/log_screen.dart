import 'package:material_ui/material_ui.dart';
import 'package:mindpalace/core/debug_log.dart';
import 'package:flutter/services.dart';

class LogScreen extends StatefulWidget {
  const LogScreen({super.key});

  @override
  State<LogScreen> createState() => _LogScreenState();
}

class _LogScreenState extends State<LogScreen> {
  final ScrollController _scrollController = ScrollController();
  void Function(String)? _sub;
  List<String> _lines = [];

  @override
  void initState() {
    super.initState();
    _lines = DebugLog().logs;
    _sub = (line) {
      if (mounted) {
        setState(() {
          _lines.add(line);
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scrollController.hasClients) {
            _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
          }
        });
      }
    };
    DebugLog().addListener(_sub!);
  }

  @override
  void dispose() {
    if (_sub != null) {
      DebugLog().removeListener(_sub!);
    }
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Debug Logs', style: TextStyle(color: Colors.white)),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy, color: Colors.white54),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: _lines.join('\n')));
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Logs copied'), duration: Duration(seconds: 1)),
                );
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, color: Colors.white54),
            onPressed: () {
              DebugLog().clear();
              setState(() => _lines = []);
            },
          ),
        ],
      ),
      body: ListView.builder(
        controller: _scrollController,
        reverse: false,
        itemCount: _lines.length,
        itemBuilder: (context, index) {
          final line = _lines[index];
          final isError = line.contains('ERROR') || line.contains('Failed') || line.contains('Exception');
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
            child: Text(
              line,
              style: TextStyle(
                color: isError ? Colors.redAccent : Colors.white70,
                fontSize: 11,
                fontFamily: 'monospace',
              ),
            ),
          );
        },
      ),
    );
  }
}   