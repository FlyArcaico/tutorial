# Prueba de concepto del Pícaro: recursos subidos a Roblox

Subidos con Open Cloud desde Studio (cuenta del dueño, juego privado "Slime Ascension",
universe 10779660512). Todos aprobados por moderación. **No están integrados en el juego.**

| Recurso | Versión | Asset ID | Notas |
|---|---|---|---|
| Bufanda (modelo, ropa por capas) | v1 | 139797205172565 | Demasiado ancha en el cuerpo de bloques (descartada) |
| Bufanda (modelo, ropa por capas) | v2 | 128809435759570 | Base más estrecha (la buena) |
| Color bufanda (alfa = máscara de tinte) | v1 | 71210067248621 | |
| Color bufanda | v2 | 99338001631350 | |
| Brazal derecho (modelo) | v1 | 75446720291190 | Ver nota del eje X |
| Brazal izquierdo (modelo) | v1 | 105583503606164 | Ver nota del eje X |
| Color brazal | v1 | 81088707045610 | Cuero demasiado oscuro en Roblox |
| Color brazal | v2 | 83654816057792 | Cuero más claro (la buena) |

## Montaje usado en la prueba
- Bufanda: `Accessory` con la malla importada como `Handle` (se quita el `Motor6D`), su
  `WrapLayer` tal cual, `BodyFrontAttachment` en el centro (CFrame identidad) y
  `SurfaceAppearance.ColorMap` = color v2 con `AlphaMode = TintMask`. Tinte: `SurfaceAppearance.Color`.
- Brazal: `MeshPart` soldado al antebrazo. Tamaño = tamaño base × escala del cuerpo × (tamaño
  real del antebrazo / 1.001, 1.1175, 1.002). Desplazamiento desde el centro del antebrazo:
  (±0.0127, -0.0771, 0) × la misma escala.

## Problemas encontrados y su causa
1. **El importador pierde el mapa de color** (el material de Blender pasa por un nodo de
   mezcla para el tinte). Solución: subir el PNG de color aparte y ponerlo en `ColorMap`.
2. **El eje X se invierte** entre Blender y Roblox: la malla "R" queda con la placa hacia
   dentro en el brazo derecho. Solución: exportar con los nombres R/L intercambiados (o
   espejar en el script) — probado en Studio intercambiándolos.
3. **La base ancha de la bufanda** se convierte en los brazos al ajustarse al cuerpo de bloques
   (el maniquí tiene hombros estrechos). Solución (v2): mantener la pieza dentro del cuello y
   el arranque del pecho.
