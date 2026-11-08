enum AiProvider {
  claude(
    'Claude',
    'console.anthropic.com',
    'api.anthropic.com',
    'claude-opus-5-5',
  ),
  openai('OpenAI', 'platform.openai.com', 'api.openai.com', 'gpt-5');

  const AiProvider(this.label, this.keyHost, this.host, this.defaultModel);

  final String label;
  final String keyHost;
  final String host;
  final String defaultModel;
}
