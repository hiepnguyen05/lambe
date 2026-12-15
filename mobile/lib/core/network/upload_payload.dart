class UploadPayload {
  final List<int> bytes;
  final String fileName;
  final String? filePath;

  const UploadPayload({
    required this.bytes,
    required this.fileName,
    this.filePath,
  });
}
