# Gym Data · Recorrido

App web para el recorrido quincenal de mantenimiento y limpieza de un gimnasio: checklist por sector, fotos, dictado por voz e informes por área (mail, WhatsApp, compartir con fotos).

Sitio estático (HTML + supabase-js), sin build.

## Puesta en marcha
1. Crear un proyecto en Supabase y correr `supabase/schema.sql` en el SQL Editor.
2. Completar `config.js` con la URL del proyecto y la publishable (anon) key.
3. En Supabase → Authentication, crear tu usuario (o usar "Crear cuenta" en la app) y después desactivar los registros abiertos.
4. Desplegar en Vercel como proyecto estático (Framework: Other, sin comando de build).

## Perfiles y permisos

- La primera cuenta que se crea queda como **dirección** (ve y edita todo). Las demás quedan **pendientes** hasta que la dirección las apruebe en la pestaña **Equipo**.
- En **Equipo** se asigna rol, cargo y sectores. Hay armado rápido para *Coordinadora de pileta* (PILETA + VESTUARIO NIÑAS/NIÑOS) y *Coordinadora de servicio* (el resto). Los sectores son editables por persona.
- Los permisos se aplican en la base (RLS): una coordinadora no puede leer ni escribir sectores que no tiene asignados.
- La pestaña **Registro** muestra la actividad de cada perfil (la dirección ve todos y puede bajarlo a Excel).
- Si ya tenías el schema cargado, volvé a correr `supabase/schema.sql` completo: es idempotente y migra los recorridos anteriores.

## Informe

El informe se baja en **Excel** (hoja Recorrido + hoja Fotos con cada foto rotulada con sector, espacio y tipo). Para WhatsApp, "Preparar fotos" estampa el rótulo en cada imagen y las envía en tandas de 10 (límite del navegador).

## Varios gimnasios

- La app es multi-gimnasio: cada gimnasio tiene sus propios sectores, áreas, perfiles, recorridos y registro, y no ve los de otro (se aplica en la base con RLS).
- Para entrar se piden **email, contraseña y gimnasio** (el nombre; no importan tildes ni mayúsculas).
- **Gimnasio nuevo:** solo lo da de alta el director (`director.gymdata@gmail.com`, tabla `gd_superadmins`) desde la pestaña **Gimnasios**. Ahí crea el gimnasio y carga sus sectores y espacios **una sola vez**: subiendo un Excel (columnas Sector y Espacio, hay plantilla descargable), a mano, o con el modelo de Megatlon Núñez. Desde la misma pestaña entra a cualquier gimnasio. Nadie más puede crear gimnasios (ni llamando a la API directamente).
- **Aislamiento:** cada cuenta pertenece a un solo gimnasio y no puede ver ni escribir en otro. La cuenta del director debe registrarse **primero** desde “Crear cuenta” (cualquier gimnasio existente) o con ese email antes de que lo haga otra persona.
- **Equipo de un gimnasio:** cada persona usa “Crear cuenta en este gimnasio” con el nombre exacto; queda pendiente hasta que la dirección le asigne rol y sectores.
- Las cuentas que existían antes quedaron dentro de “Megatlon Núñez”. Hay que volver a correr `supabase/schema.sql` completo (es idempotente).

## Urgente

Cada espacio tiene un botón **🔴 Urgente**. Los espacios urgentes salen primero en todos los informes (bloque “URGENTES · ALTA PRIORIDAD”), el asunto del mail lleva “[URGENTE]”, el sector muestra cuántos hay y el Excel tiene la columna Prioridad.

## Estadísticas, alcance por área y máquinas
- **Primera página (solo dirección):** arriba va “Cumplimiento del recorrido” (espacios con funcionamiento y limpieza marcados sobre el total, y qué sectores tienen espacios sin ver). Debajo, una tarjeta por transversal: pendientes sobre relevados, urgentes y desglose por sector. Un espacio está pendiente para un área mientras le llegue algún punto; el avance de los trabajos queda para otra etapa.
- **Sectores que atiende (Transversales):** cada área tiene un alcance. Define el total de su estadística y qué sectores entran en su PDF y su Excel. Predeterminado: Mantenimiento propio, Limpieza y las demás, todos; Mantenimiento de máquinas, los sectores marcados “de máquinas”; Tapicero, el sector de máquinas mecánicas.
- **¿A quién corresponde?** En los sectores de máquinas, cada espacio y cada nota de mantenimiento se asigna a Mant. propio, Mant. de máquinas o Ambos (por defecto, Mant. de máquinas). Con la tilde “Tapicería” en una área, el botón **Tapizar** aparece en los espacios de los sectores que esa área atiende y los envía a su informe. Se agrega el área Tapicero sola si el gimnasio tiene sectores de máquinas.
- **PDF para WhatsApp:** cada área genera un PDF con urgentes primero, sus sectores y cada foto con “Sector > Espacio / tipo: texto”. En el celular se comparte por el menú de compartir; en la compu se descarga y se adjunta en el chat. Reemplaza al texto largo y a las fotos por tandas.
- **Correo:** el borrador `.eml` lleva un Excel adjunto solo con los sectores del área (hojas Urgentes, Pendientes, Recorrido y Fotos). “Descargar Excel con fotos” del resumen sigue siendo el recorrido completo.
- Datos: se agregan `d` (a quién corresponde) y `tp` (tapizar) a cada espacio y nota, y `scope` a cada área. No hay cambios de SQL.
