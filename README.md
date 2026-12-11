# Jardín de Huellas

Un cementerio-jardín virtual para recordar mascotas queridas con una lápida, su historia y fechas opcionales.

## Conectar Supabase

1. En el SQL Editor del proyecto, ejecuta `schema.sql`. Esto crea la tabla `memorials` y activa actualizaciones en vivo.
2. En `index.html`, cambia `YOUR_SUPABASE_URL` y `YOUR_SUPABASE_ANON_KEY` por la Project URL y la publishable/anon key del proyecto (Project Settings → API).
3. Publica `index.html` con GitHub Pages o Vercel.

La app usa Supabase Database y Realtime. Las historias se guardan en el jardín público; el formulario avisa a la persona antes de compartir.
