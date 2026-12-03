<!-- responsable: Andrés | estado: borrador -->
# 2. Alcance

## 2.1 Incluido

Épicas HE-01 a HE-06 con las historias de usuario de la sección 7.

## 2.2 Excluido

- EX-01. Módulos 8, 9 y 10 del documento de requisitos original. [PENDIENTE: nombre y descripción de cada módulo para que puedan identificarse.]
- EX-02. Flujo de solicitud de acceso con aprobación o rechazo. Descartado el 2026-09-11: el Administrador crea las cuentas directamente y asigna el rol en la misma operación.

## 2.3 Priorización

Método MoSCoW. [PENDIENTE: prioridad de cada HU (Must, Should, Could, Won't).]

## 2.4 Decisiones abiertas

- DA-01. [CONFIRMAR: un usuario puede tener varios roles (el modelo de datos ya lo admite). Mecanismo de interfaz: (1) un rol activo a la vez con selector de rol; (2) todos los roles activos simultáneamente, con desactivación temporal por parte del Administrador.]
- DA-02. [CONFIRMAR: el rol Psicólogo es exclusivo (no combinable con Asistente ni Marketing) para restringir el acceso a información clínica.]
- DA-03. [CONFIRMAR: duración de las citas. El sistema agenda bloques de 1 hora; se propuso evaluar citas de 40 minutos.]
- DA-04. [CONFIRMAR: el botón de "consultante no asistió" se habilita siempre o solo cuando ya pasó la hora de la cita. El código actual deja al psicólogo marcar "No asistió" con confirmación irreversible.]
- DA-05. [CONFIRMAR: cierre con la fundación. Propuesta de Felipe: ceder los derechos y transferirle las cuentas antes del 11/12. Posición de la líder: licencia de uso a la Fundación con reconocimiento de autoría y derecho a mostrar el proyecto, y cuentas a nombre de la Fundación con firma de la representante legal, cambio de claves, entrega "tal como está" y paz y salvo escrito. Falta consenso del equipo.]
