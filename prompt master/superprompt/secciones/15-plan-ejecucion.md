<!-- responsable: Andrés, Dayana | estado: borrador -->
# 15. Plan de ejecución

## 15.1 Fases

| Fase | Entregable | Secciones | Épicas |
|---|---|---|---|
| 0 | Análisis del repositorio existente (0.7) o estructura base del proyecto | 4 | - |
| 1 | Esquema de base de datos, migraciones y datos semilla | 6 | - |
| 2 | Autenticación, usuarios, roles y auditoría | 3, 8, 9 | HE-01 |
| 3 | Consultantes y acudientes | 7, 9 | HE-02 |
| 4 | Agenda | 7, 9, 10 | HE-03 |
| 5 | Contenido institucional y sitio público | 7, 11 | HE-04 |
| 6 | Donaciones y reportes | 7, 9, 10 | HE-05, HE-06 |
| 7 | Endurecimiento de seguridad, pruebas e2e y despliegue | 8, 12 | - |
| 8 | Documentación final | 13 | - |

## 15.2 Definición de terminado (por HU)

- Todos los escenarios de la HU pasan como pruebas automatizadas.
- Sin errores de lint ni de compilación.
- Pull Request revisado y aprobado.
- Documentación afectada actualizada.
- Desplegado en el entorno de pruebas.

## 15.3 Equipo y roles del proyecto

| Persona | Rol en el proyecto | Cuenta de Git |
|---|---|---|
| Dayana (Liseth Dayana Rivera Granada) | Líder del equipo; Product Owner y Scrum Master desde mediados de octubre de 2026; manuales y videos | `Liseth Rivera` |
| Braian Rey | Desarrollo frontend | `BraianRey` |
| Julián Rojas López | Desarrollo backend, base de datos y automatización | `Julián Rojas López` y `lopez` (son la misma persona) |
| Andrés Felipe Sandino | Calidad (QA) y apoyo en desarrollo | `SandinoAND` |

- El docente del curso es César Pardo. El cliente es la Fundación Dejando Huellas Felices.
- El seguimiento detallado de quién hizo qué está en `prompt master/SEGUIMIENTO.md`.

## 15.4 Cierre del proyecto

- Cada miembro entra a la aplicación desplegada con cada rol, recorre los flujos y reporta los hallazgos en el canal `qa`; los de backend van a Julián.
- Entregar los manuales y los videos (sección 13.3).
- Resolver con la fundación el traspaso de derechos y de cuentas (decisión abierta DA-05).
