# Jardín de Huellas

Un jardín virtual para recordar mascotas queridas con una lápida, su historia y fechas opcionales.

## Activar el jardín

1. En Supabase, abre **SQL Editor** y ejecuta `schema.sql`. En una tabla existente conserva los recuerdos previos como aprobados y deja los nuevos en revisión.
2. En `index.html`, configura `SUPABASE_URL` y `SUPABASE_ANON_KEY` con la Project URL y la publishable/anon key de **Project Settings → API**. Nunca pegues una `service_role` o secret key en este archivo.
3. Publica con Vercel o GitHub Pages.

## Revisar recuerdos

Los nuevos recuerdos quedan con estado `pending` y no son visibles en el jardín. En Supabase, abre **Table Editor → memorials**, filtra por `status = pending` y cambia a `approved` para publicar o `rejected` para descartarlo. También se pueden revisar en SQL Editor:

```sql
-- Aprobar un recuerdo después de revisarlo
update public.memorials set status = 'approved' where id = 'UUID_DEL_RECUERDO';

-- Rechazarlo
update public.memorials set status = 'rejected' where id = 'UUID_DEL_RECUERDO';
```

La web pública no tiene permisos para aprobar, editar o borrar recuerdos. Solo muestra los aprobados.

## Controles antiabuso

- Los envíos entran como `pending`; PostgreSQL fuerza ese estado y bloquea enlaces/correos.
- Límites de longitud, especie permitida y fechas en orden.
- Campo trampa para bots y espera de 10 minutos, con tope de 5 envíos al día por navegador.
- RLS oculta recuerdos pendientes y bloquea cambios desde la web pública.

El límite por navegador es una barrera básica: se puede saltar limpiando los datos del navegador o usando otro dispositivo. La moderación sí impide que un envío aparezca en público hasta que lo apruebes. Si llega mucho spam, se puede sumar CAPTCHA/Turnstile.

La app usa Supabase Database y Realtime. Antes de enviar, cada persona acepta que su historia podrá verse públicamente si se aprueba.

