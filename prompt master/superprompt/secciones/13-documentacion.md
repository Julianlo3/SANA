<!-- responsable: Dayana | estado: borrador -->
# 13. Documentación a generar

## 13.1 Idioma y documentación del código fuente

- La documentación de código fuente debe estar en inglés técnico, corto y consistente; no documentar símbolos nuevos en español.
- Documentar funciones, componentes, hooks, tipos/interfaces, constantes globales y otras declaraciones relevantes de ámbito de archivo.
- Usar JSDoc con descripción, `@param` para cada parámetro y `@returns` cuando aplique:

```ts
/**
 * <Short technical description of purpose and behavior.>
 * @param <parameterName> <Short parameter description.>
 * @returns <Result description.>
 */
```

- Para tipos, interfaces y constantes sin parámetros, usar una descripción breve en inglés. No inventar `@param` o `@returns` cuando no aplican.
- Los comentarios narrativos que expliquen un comportamiento puntual, y no documenten una API o declaración, pueden conservar el idioma del contexto.
- La documentación dirigida a usuarios, mensajes e interfaz permanece en español.

## 13.2 Entregables del proyecto

| Archivo | Contenido |
|---|---|
| `README.md` | Descripción, requisitos, instalación, ejecución local, variables de entorno |
| `docs/arquitectura.md` | Diagramas Mermaid (componentes, despliegue) y justificación de patrones |
| `docs/modelo-datos.md` | Diagrama ER y diccionario de datos |
| `docs/api.md` | Referencia de endpoints (o enlace a OpenAPI) |
| `docs/manual-usuario.md` | Procedimientos por rol |
| `docs/despliegue.md` | Procedimiento de despliegue y configuración de entornos |
| `docs/decisiones.md` | Registro de decisiones (formato en 0.5) |

## 13.3 Entregables de cierre (diciembre de 2026)

| Entregable | Formato | Estado |
|---|---|---|
| Manual de usuario | Word (`SANA_Manual_de_Usuario.docx`), 9 capítulos: página pública y un capítulo por rol (consultante, psicólogo, asistente administrativa, administrador, marketing y diseño) | Redactado. Faltan las capturas de pantalla, marcadas en el documento como `[ IMAGEN n.n ]`. |
| Manual técnico | Word (`SANA_Manual_Tecnico.docx`), 13 capítulos: arquitectura, instalación, variables de entorno, seguridad, integraciones, despliegue, CI/CD, mantenimiento y traspaso de cuentas | Redactado a partir del código. [CONFIRMAR: despliegue en Render, Vercel y Neon con quien administra esas cuentas.] |
| Videos tutoriales por rol | Un video por rol con narración de voz de IA, como exige el docente | Guiones y descripciones listos para los cinco roles. [CONFIRMAR: grabación y publicación.] |
| Actualización de historias de usuario y diagramas | Excel de HU y diagramas E/R, paquetes y despliegue | [PENDIENTE] |

Convenciones de los manuales: colores de la fundación (turquesa `#43ACB6` y `#2E8C96`, rosado `#EB5886`, azul marino `#134176`), logo de la fundación en portada y encabezado, y tipografía Calibri para que se vea igual en cualquier computador.
