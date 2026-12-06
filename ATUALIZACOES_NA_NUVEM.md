# Atualizações pela nuvem

O Miau Remédios consulta a GitHub Release pública mais recente de `claralimasilva/miau-remedios`. Quando há uma versão superior, o aplicativo apresenta as notas, baixa o APK, valida o SHA-256 e abre o instalador do Android. A instalação exige confirmação do usuário.

Para publicar uma versão, envie o código para `main` e publique uma GitHub Release com uma tag no formato `vX.Y.Z`. O workflow `.github/workflows/release-apk.yml` compila e anexa o APK e seu checksum à Release.

**Assinatura:** todas as versões precisam usar o mesmo keystore/certificado da versão instalada no aparelho. Não gere uma chave nova para substituir a chave original. Consulte [GITHUB_ATUALIZACOES.md](GITHUB_ATUALIZACOES.md) para configurar os segredos e publicar releases.
