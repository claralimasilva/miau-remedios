/// Formas do catálogo oficial, independentes de Flutter para serem testáveis
/// em Dart puro. O diálogo converte para `MedicationForm`.
enum CatalogForm {
  tablet('Comprimido'),
  capsule('Cápsula'),
  drops('Gotas'),
  liquid('Xarope ou solução');

  const CatalogForm(this.label);
  final String label;
}
