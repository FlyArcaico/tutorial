# Caras anime (accesorio de cara): prueba en Studio — NO integradas

## Problema encontrado
Las caras de Tensura del catálogo (Rimuru, Benimaru, Shion, Shuna, Milim, Diablo) y casi todas
las caras "de personaje" son CARCASAS de toda la cabeza con la piel pintada: no respetan el tono
de piel del personaje (con piel oscura la cara sigue clara) y en algunas asoma la frente.
Fotos: problema_carcasa_rimuru_piel_oscura.jpg, problema_carcasas_tensura.jpg.
Probadas y descartadas: 73013089602417, 108491648492355, 135110060463814, 14116612191, 82827038879769,
125887092379804, 136885998588358, 135334019925984, 13116248574, 102343675132064, 105284462994331,
111149021629257, 90652573793072, 72824193041107, 125362505673540, 132866245958908, 118622262558198,
127000045229042, 71075651116549, 127250486411230, 71764896401380, 92200172538340, 17524207293.

## Las que sirven: caras "finas" (solo ojos/cejas/boca, respetan la piel)
Filtro automático: Handle de menos de 0,45 de fondo. 62 encontradas de 221 revisadas.
En las fotos caras_XX la de la IZQUIERDA es el número más alto del par.

| Foto | Izquierda | Derecha |
|---|---|---|
| caras_01 | 101837739626740 Anime Eyes Blue (Re:PUFF) | 91783853633090 Anime Eyes Red (Re:PUFF) |
| caras_02 | 127799610310190 Anime Face (Re:PUFF) — ojos serios, nariz y boca | 12528236856 Anime Face 3D (Headpets) — ojos cerrados felices |
| caras_03 | 117085386754639 Heterocromía + cicatriz (Kresline') | 101185484696697 Ojos grises + cicatriz (Kresline') |
| caras_04 | 119748567507791 3D Anime Boy Eyes (MANA 003) | 85840385297883 Anime Boy Eyes (MANA 003) |
| caras_05 | 72293439541593 Ojos rojos tipo Sharingan (TRUEgligreez) | 139073001993458 Anime shy girl eyes, ojos grandes ($ilentHe4rt) |
| caras_06 | 92738692215764 Shy Boy Eyes (ZUVURE) | 134447567027908 Lost Boy Eyes (ZUVURE) |
| (vista antes) | 124330487611690 Gojo Face (Anime Visage) — ojos azules intensos | |

Nota: muchas son solo ojos (sin boca). Se pueden combinar con la boca y las cejas de nuestras
caras propias (shared/CharacterCatalog) para que no quede la cara vacía.

## Descartadas por el dueño (no se ven bien)
- 92738692215764 Shy Boy Eyes y 134447567027908 Lost Boy Eyes (ojos medio cerrados, planos) — caras_06
- 139073001993458 Anime shy girl eyes (ojos negros enormes) — caras_05 derecha
- 101837739626740 Anime Eyes Blue y 91783853633090 Anime Eyes Red (Re:PUFF, ojos pequeños y apretados) — caras_01

## Siguen en la lista
127799610310190 (seria con nariz y boca) · 12528236856 (ojos cerrados felices) · 117085386754639 (heterocromía + cicatriz) ·
101185484696697 (grises + cicatriz) · 119748567507791 y 85840385297883 (ojos de chico) · 72293439541593 (tipo Sharingan) ·
124330487611690 (estilo Gojo)

## Prueba "que valga cualquier piel" (2026-11-29)
Probadas 53 caras completas sobre piel oscura, incluidas las "(Colorable)" de Secret Society BLANKET,
las "[Custom Skintone]" de VERSANI y 20 Rimuru/Tensura más. Además se cambió el color de la pieza
(Handle.Color) por si la piel de la textura fuera transparente: NINGUNA cambió. Todas las caras
completas del catálogo traen la piel pintada. "Colorable" = el mismo diseño vendido en varios tonos
(Skin Tone 1…9, artículos distintos), no una cara que se adapte.
Fotos: prueba_piel_oscura_coloreables.jpg, prueba_piel_oscura_rimuru.jpg.
