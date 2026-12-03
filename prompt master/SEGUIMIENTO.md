# Seguimiento del proyecto SANA

Registro de quién hizo qué. Se actualiza a mano o pidiéndoselo a la IA con `git log`. Última actualización: 2026-12-02 (repositorio al 2026-12-01).

## 1. Equipo y cuentas de Git

| Persona | Rol | Cuenta(s) de Git |
|---|---|---|
| Dayana (Liseth Dayana Rivera Granada) | Líder; Product Owner y Scrum Master desde ~16/10/2026; manuales y videos | `Liseth Rivera` |
| Braian Rey | Frontend | `BraianRey` |
| Julián Rojas López | Backend, base de datos y automatización | `Julián Rojas López`, `lopez` |
| Andrés Felipe Sandino | QA y apoyo en desarrollo | `SandinoAND` |

Regla: en los conteos, las dos cuentas de Julián se suman y la cuenta `Liseth Rivera` es Dayana.

## 2. Commits por persona y por área

Un commit se cuenta en cada área que modificó, por eso las filas no suman el total.

| Persona | Commits | Primer y último commit | Backend | Frontend | Base de datos | Automatización | Docs / prompt master |
|---|---|---|---|---|---|---|---|
| Julián Rojas López | 247 | 05/09 – 01/12 | 70 | 14 | 14 | 23 | 4 / 3 |
| Braian Rey | 162 | 08/09 – 01/12 | 89 | 56 | 23 | 0 | 0 / 4 |
| Dayana | 122 | 09/09 – 09/10 | 3 | 103 | 0 | 1 | 0 / 0 |
| Andrés Felipe Sandino | 54 | 14/09 – 30/11 | 15 | 40 | 10 | 0 | 0 / 0 |

## 3. Actividad reciente (1 de diciembre de 2026)

| Quién | Qué |
|---|---|
| Julián | Correo de agradecimiento por donación y webhook de Wompi; script de reinicio de la batería de pruebas de Postman; ajuste de fechas a zona horaria America/Bogota |
| Braian | Restricciones, tardanza y citas sin fecha en frontend; correcciones de SonarQube |

## 4. Seguimiento por tarea

| Tarea | Responsable | Estado |
|---|---|---|
| Manual de usuario | Dayana | Redactado; faltan las capturas de pantalla |
| Manual técnico | Dayana | Redactado desde el código; falta confirmar el despliegue con quien administra las cuentas |
| Videos tutoriales (5 roles) | Dayana | Guiones y descripciones listos; falta grabar |
| Actualizar historias de usuario y diagramas | Dayana | Pendiente |
| Actualizar prompt master | Dayana | En curso (secciones 02, 03, 04, 05, 06, 10, 13 y 15) |
| Pruebas con cada rol en la app desplegada y reporte en `qa` | Todo el equipo | Pendiente |
| Hallazgos de backend a Julián | Todo el equipo | Pendiente |
| Confirmar con la fundación: WhatsApp o correo, Wompi en producción o pruebas | Andrés (Felipe como contacto) | Pendiente |
| Decisión sobre cesión de derechos y traspaso de cuentas (DA-05) | Todo el equipo | Pendiente de acuerdo del equipo |

## 5. Cómo mantener este archivo

1. Ejecuta `git log --format='%an|%ad|%s' --date=short` y agrupa los autores según la sección 1.
2. Actualiza las tablas 2 y 3.
3. Actualiza la tabla 4 con el estado real de cada tarea.
4. Regenera el prompt master con `python3 "prompt master/superprompt/build.py"`.
