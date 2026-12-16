import 'package:editaiapp/features/editor/domain/atalho_ia.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const noel = AtalhoIa(
    slug: 'papainoel',
    title: 'Foto com o Papai Noel',
    category: 'natal',
    aliases: ['papai-noel', 'noel'],
  );
  const cenario = AtalhoIa(
    slug: 'trocar-cenario',
    title: 'Trocar cenários',
    category: 'essenciais',
    aliases: ['fundo'],
  );
  const reveillon = AtalhoIa(
    slug: 'reveillon',
    title: 'Réveillon na praia',
    category: 'natal',
  );
  final all = [noel, cenario, reveillon];

  test('normaliza acento, maiúscula e hífen', () {
    expect(normalizeCommand('/Papai-Noel'), 'papainoel');
    expect(normalizeCommand('Réveillon'), 'reveillon');
  });

  test('lê comando e o resto do pedido', () {
    final c = SlashCommand.parse('/TrocarCenario  na neve ')!;
    expect(c.key, 'trocarcenario');
    expect(c.rest, 'na neve');
    expect(SlashCommand.parse('troque o fundo'), isNull);
  });

  test('acha atalho por slug e apelido', () {
    expect(findAtalhoByCommand(all, 'papainoel'), noel);
    expect(findAtalhoByCommand(all, 'noel'), noel);
    expect(findAtalhoByCommand(all, 'trocarcenario'), cenario);
    expect(findAtalhoByCommand(all, 'fundo'), cenario);
    expect(findAtalhoByCommand(all, 'xyz'), isNull);
  });

  test('sugere enquanto digita', () {
    expect(suggestAtalhos(all, 'pa').first, noel);
    expect(suggestAtalhos(all, 'rev'), [reveillon]);
    expect(suggestAtalhos(all, ''), hasLength(3));
  });

  test('comando mostrado e créditos com várias fotos', () {
    expect(cenario.command, '/trocarcenario');
    const m = AtalhoIa(
        slug: 'montagem', title: 'M', category: 'essenciais', maxImages: 4, minImages: 2);
    expect(m.creditsFor(3), 13);
  });
}
