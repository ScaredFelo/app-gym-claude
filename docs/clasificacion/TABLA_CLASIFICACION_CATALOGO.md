# Tabla de clasificación compuesto / aislamiento del catálogo

Fuente: `Resources/ExerciseCatalog.json`, campo `typeRaw` de `uniqueExercises` (columna «Tipo» de la hoja «Ejercicios únicos»). Es el tipo que aplica `ExerciseClassificationService` a los ejercicios del catálogo existentes al arrancar.

Total: 45 ejercicios. Complejos: 20. Aislamiento: 25.

| # | Ejercicio | Tipo | Rango de repeticiones |
|---|---|---|---|
| 1 | Abduccion en maquina | Aislamiento | 8-10 |
| 2 | Aduccion de cadera en maquina | Aislamiento | 8-10 |
| 3 | Aperturas en máquina contractora (Peck deck) | Aislamiento | 8-10 |
| 4 | Curl bayesiano en polea | Aislamiento | 8-10 |
| 5 | Curl con barra EZ | Aislamiento | 8-10 |
| 6 | Curl predicador | Aislamiento | 8-10 |
| 7 | Flexion de pierna sentado | Aislamiento | 8-10 |
| 8 | Flexion de pierna estirado | Aislamiento | 8-10 |
| 9 | Curl martillo con mancuernas | Aislamiento | 8-10 |
| 10 | Curl martillo en polea con cuerda | Aislamiento | 8-10 |
| 11 | Elevacion de talones de pie | Aislamiento | 8-10 |
| 12 | Elevación de talones en prensa | Aislamiento | 8-10 |
| 13 | Elevacion talones sentado | Aislamiento | 8-10 |
| 14 | Elevaciones laterales con mancuernas | Aislamiento | 8-10 |
| 15 | Elevaciones laterales en máquina | Aislamiento | 8-10 |
| 16 | Elevaciones laterales en polea | Aislamiento | 8-10 |
| 17 | Encogimientos de trapecio en máquina | Aislamiento | 8-10 |
| 18 | Extension de quadriceps | Aislamiento | 8-10 |
| 19 | Pushdowns | Aislamiento | 8-10 |
| 20 | Extensión de tríceps sobre la cabeza | Aislamiento | 8-10 |
| 21 | Face pull en polea alta | Aislamiento | 8-10 |
| 22 | Fondos en paralelas | Compuesto | 6-8 |
| 23 | Hip thrust en máquina | Compuesto | 6-8 |
| 24 | Aperturas inversas en maquina | Aislamiento | 8-10 |
| 25 | Jalón al pecho | Compuesto | 6-8 |
| 26 | Jalón unilateral en polea alta | Compuesto | 6-8 |
| 27 | Peso muerto rumano (RDL) | Compuesto | 6-8 |
| 28 | Peso muerto rumano con mancuernas | Compuesto | 6-8 |
| 29 | Peso muerto rumano en multipower | Compuesto | 6-8 |
| 30 | Prensa de piernas inclinada | Compuesto | 6-8 |
| 31 | Prensa de piernas pies bajos | Compuesto | 6-8 |
| 32 | Press banca inclinado con mancuernas | Compuesto | 6-8 |
| 33 | Press banca inclinado | Compuesto | 6-8 |
| 34 | Press de hombro en máquina | Compuesto | 6-8 |
| 35 | Press frances | Aislamiento | 8-10 |
| 36 | Press plano con mancuernas | Compuesto | 6-8 |
| 37 | Press plano en máquina convergente | Compuesto | 6-8 |
| 38 | Pullover en polea alta | Aislamiento | 8-10 |
| 39 | Remo con pecho apoyado en máquina | Compuesto | 6-8 |
| 40 | Remo en polea baja (Gironda agarre cerrado) | Compuesto | 6-8 |
| 41 | Remo libre con barra | Compuesto | 6-8 |
| 42 | Cruces de polea sentado | Aislamiento | 8-10 |
| 43 | Bulgaras | Compuesto | 6-8 |
| 44 | Sentadilla hack en máquina | Compuesto | 6-8 |
| 45 | Sentadilla pendular en máquina | Compuesto | 6-8 |

## Revisión pendiente

- Esta tabla no se ha revisado todavía con el propietario. Antes de fusionar el PR debe confirmarse.
- Ejercicios de la app que no están en el catálogo (por ejemplo, Press banca plano o cardio): conservan el tipo que ya tienen, no se reclasifican.
- Ejercicios creados o importados por el usuario: quedan pendientes hasta que elija el tipo en la ficha.
