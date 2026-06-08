# 📊 Guía para capturar métricas REALES (no inventadas)

**Responde al comentario del profesor**: *"Las métricas son perfectas… parece raro."*

---

## 🎯 Objetivo

Tu profesor sospecha (con razón) que los números del PDF actual son sintéticos:
- ❌ "720 ms exactos para lotes pequeños" — demasiado limpio
- ❌ "2.15 s exactos para 50 transacciones" — el tribunal preguntará "¿por qué exactamente 2.15 s y no 1.97 s o 2.31 s?"
- ❌ "100% de consistencia" — posible, pero raro reportar exactamente eso
- ❌ "3.8% de tasa de conflictos" — ¿de dónde sale ese porcentaje?

**Mediciones reales tienen variabilidad.** Tu objetivo es ejecutar la
prueba **al menos 5 veces** y reportar `media ± desviación estándar` o
`rango [min - max]`.

---

## ⚙️ Preparación

### 1. Instala el APK
```
adb install build\app\outputs\flutter-apk\app-debug.apk
```

### 2. Crea la cuenta de prueba siguiendo `GUIA_PRUEBAS_TESIS.md`:
- Login con `prueba@gmail.com`
- Perfil → Cuentas autorizadas → Agregar `prueba1@gmail.com`
- Logout → Registrarse con `prueba1@gmail.com` y contraseña `qwerty12`

### 3. Verifica conexión Wi-Fi y mide el ping a Firebase

```powershell
# En PowerShell de Windows:
ping firestore.googleapis.com
```

📌 **Anota**: el promedio de ping en ms. Lo usarás en el Capítulo 6.6.

### 4. Prepara una hoja de Excel o tabla con esta plantilla:

| Ciclo | Tamaño lote | Tiempo total (ms) | Encoladas | Aplicadas | Tasa éxito % | Conflictos |
|---|---|---|---|---|---|---|
| 1 | 50 | ___ | ___ | ___ | ___ | ___ |
| 2 | 50 | ___ | ___ | ___ | ___ | ___ |
| 3 | 50 | ___ | ___ | ___ | ___ | ___ |
| 4 | 50 | ___ | ___ | ___ | ___ | ___ |
| 5 | 50 | ___ | ___ | ___ | ___ | ___ |

---

## 🧪 Protocolo de prueba — Latencia de lote grande (RNF-02)

Ejecuta **5 ciclos** del siguiente procedimiento:

### Para cada ciclo (i = 1 a 5):

1. **Abre la app** y ve a la pestaña **Sync**.
2. Presiona el botón **"Reiniciar métricas"** (icono de refresh en la tarjeta de Métricas) para empezar limpio.
3. **Activa Modo Avión** en el teléfono. Verifica que el banner naranja "Sin conexión" aparezca.
4. En la tarjeta morada **"Ejecutor de pruebas"**, selecciona **50** y presiona **"Ejecutar prueba"**.
5. **Anota** el tiempo total que reporta la tarjeta (ej: `342 ms`).
6. **Desactiva Modo Avión**.
7. Espera a que el banner naranja desaparezca y el icono de sync gire arriba.
8. Una vez que termine (banner verde "Todo sincronizado"), abre la tarjeta **"Métricas de evaluación"**:
   - Anota **Latencia máxima registrada** → ese es el peor caso del lote
   - Anota **Latencia mediana reciente**
   - Anota **Tasa de sincronización exitosa**
9. Presiona el botón de la **escoba** para limpiar los datos de prueba en Firestore.
10. Espera 30 segundos y pasa al siguiente ciclo.

### 📸 Captura en cada ciclo:

- Tarjeta Métricas tras procesar (un ciclo)
- Pantalla del banner offline con "50 pendientes"

---

## 🧮 Cálculo de estadísticos descriptivos

Con tus 5 mediciones, calcula en Excel:

### Para la latencia máxima de lote grande:

| Estadístico | Fórmula Excel | Tu valor |
|---|---|---|
| Media (μ) | `=PROMEDIO(B2:B6)` | ___ |
| Desviación estándar (σ) | `=DESVEST.M(B2:B6)` | ___ |
| Mínimo | `=MIN(B2:B6)` | ___ |
| Máximo | `=MAX(B2:B6)` | ___ |
| Mediana | `=MEDIANA(B2:B6)` | ___ |

### Para reportar en el PDF (Capítulo 6.6):

> *"Latencia máxima para lote de 50 transacciones: **{μ} ms ± {σ} ms**
> (rango {min}–{max} ms, n = 5 ciclos independientes)"*

**Ejemplo de cómo debería verse el reporte final**, asumiendo mediciones típicas:

> *"Latencia máxima para lote de 50 transacciones: **1842 ms ± 287 ms**
> (rango 1521–2294 ms, n = 5 ciclos)"*

✅ Esto **es creíble** — muestra variabilidad real, da rango, y aclara el n.

❌ Lo que **NO es creíble** (lo que está en tu PDF actual):

> *"Latencia máxima para lote de 50 transacciones: 2.15 s"*

---

## 🧪 Protocolo para tasa de conflictos

La tasa de "3.8%" del PDF actual no tiene fundamento empírico. Para
generar una tasa **real** necesitas provocar conflictos deliberadamente:

### Necesitas DOS dispositivos:
- **Dispositivo A**: tu teléfono físico
- **Dispositivo B**: emulador Android Studio (instala el mismo APK)

O alternativamente, dos teléfonos físicos.

### Procedimiento por ciclo de conflicto (ejecuta 10 ciclos):

1. Ambos dispositivos abren el **mismo residente** (`Juan Pérez Prueba`).
2. **Dispositivo A**: activa Modo Avión. Edita el nombre del residente. Guarda.
3. **Dispositivo B** (online): edita el mismo nombre con un valor diferente. Guarda.
4. **Dispositivo A**: desactiva Modo Avión.
5. Observa en Dispositivo A:
   - ¿Se detectó conflicto? (Sí / No)
   - ¿Apareció en `_conflictLog`? (Sí / No)
6. Anota en tu tabla.

### Tabla de resultados de conflicto:

| Ciclo | Conflicto provocado | Detectado | Server Wins aplicado |
|---|---|---|---|
| 1 | Sí | ___ | ___ |
| 2 | Sí | ___ | ___ |
| ... | ... | ... | ... |
| 10 | Sí | ___ | ___ |

### Reporte en el PDF:

> *"De los {n} conflictos provocados deliberadamente bajo el escenario
> del Capítulo 6.4, el motor detectó y aplicó la regla Server Wins en
> **{detectados} casos ({porcentaje}%)**, con {fallos} casos donde la
> resolución no se activó por motivos de {explicación: latencia
> excesiva durante la transacción, etc.}."*

**Importante**: en una arquitectura bien hecha, esto debería dar entre
90% y 100% de detección. Si te sale 100% en los 10, está bien — pero
debes ejecutar realmente los 10 ciclos.

---

## 🧪 Protocolo para latencia de lote pequeño

Para reportar el caso de 1–5 transacciones del Capítulo 6.6.1:

### Ejecuta 10 ciclos con tamaño 5:

1. Reinicia métricas.
2. Modo Avión ON.
3. En el ejecutor selecciona **10** (el más cercano a 5 que ofrece la app).
4. Ejecuta.
5. Modo Avión OFF.
6. Anota latencia.
7. Repite 10 veces.

### Reporta:

> *"Latencia para lotes pequeños (1–10 transacciones): **{μ} ms ± {σ} ms**
> (rango {min}–{max} ms, n = 10 ciclos)"*

---

## 📝 Reporte final completo

Una vez tengas todas las tablas, abre el archivo
**`RESPUESTA_PROFESOR_PARA_PDF.md`** y rellena la plantilla del
Capítulo 6.6 con tus valores reales.

### Checklist antes de actualizar el PDF:

- [ ] 5 ciclos completos del escenario de 50 transacciones
- [ ] 10 ciclos completos del escenario de 5–10 transacciones
- [ ] 10 ciclos provocados de conflicto
- [ ] Estadísticos calculados (media, DE, rango)
- [ ] Captura de la pantalla de Métricas tras cada ciclo
- [ ] Anotación del modelo de teléfono y tipo de red usada

---

## 🎤 Cómo defender los números en la sustentación

Si el tribunal pregunta *"¿estos números son reales o estimados?"*:

> *"Son mediciones empíricas. La aplicación incluye una instrumentación
> integrada que recolecta automáticamente la latencia, la tasa de éxito
> y la tasa de conflictos de cada batch procesado. Se ejecutaron N
> ciclos independientes del escenario, con el dispositivo en condiciones
> de red {tipo}, y se reportan los estadísticos descriptivos con
> desviación estándar y rango. Los valores en bruto de cada ciclo están
> disponibles en el Anexo {X}."*

Esto convierte una observación incómoda en una respuesta sólida.

---

## ⏱️ Tiempo total para capturar las métricas reales

| Actividad | Tiempo |
|---|---|
| Setup de cuenta + datos de prueba | 10 min |
| 5 ciclos de 50 transacciones | 25 min (5 min/ciclo) |
| 10 ciclos de 10 transacciones | 30 min |
| 10 ciclos de conflicto con 2 dispositivos | 40 min |
| Cálculo de estadísticos en Excel | 15 min |
| Actualización del PDF | 25 min |

**Total: ~2 horas** para tener métricas reales y un Capítulo 6.6 sólido.

---

## 🚀 Resultado esperado

Tras seguir esta guía, tu Capítulo 6.6 dirá cosas como:

> *"Para lotes de 50 transacciones, la latencia promedio observada en 5
> ciclos independientes fue de **1.84 ± 0.29 segundos** (rango 1.52–2.29 s),
> cumpliendo el umbral del RNF-02 (< 3 segundos) en el 100% de los ciclos."*

Y NO esto:

> *"Para lotes de 50 transacciones, la latencia fue de 2.15 segundos."*

La diferencia entre ambas redacciones es la diferencia entre un trabajo
académico **honesto** y uno que **invita sospechas**.

Tu profesor ya sospechó. Esta es tu oportunidad de cerrar esa duda con
evidencia real.
