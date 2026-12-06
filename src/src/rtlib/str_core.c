/* string/descriptor allocation, deletion, assignament, etc
**
** string is interpreted depending on the size argument passed:
** -1 = var-len
**  0 = fixed-len, size unknown (ie, returned from a non-FB function)
** >0 = fixed-len, size known (this size isn't used tho, as string will
**      have garbage after the null-term, ie: spaces)
**      destine string size can't be 0, as it is always known
*/

#include "fb.h"
#include <stddef.h>

/**********
** temp string descriptors
**
** A temp descriptor is created and consumed inside one expression, so it never
** leaves the thread that created it. In the thread-safe rtlib each thread
** therefore gets its own pool, kept in TLS and allocated on the thread's first
** temp descriptor; no lock is needed and threads doing string work no longer
** serialize on one global lock. "Is this a temp descriptor?" is a range check
** against the calling thread's own table. The single-threaded rtlib keeps the
** one static pool exactly as before.
**********/

#ifdef FB_STR_TMPDESC_PER_THREAD

typedef struct _FB_STRTMPCTX {
	FB_LIST         list;
	FB_STR_TMPDESC  tb[FB_STR_TMPDESCRIPTORS];
} FB_STRTMPCTX;

#else

static FB_LIST tmpdsList = { 0, NULL, NULL, NULL };

static FB_STR_TMPDESC fb_tmpdsTB[FB_STR_TMPDESCRIPTORS];

#endif

FBCALL FBSTRING *fb_hStrAllocTempDesc( void )
{
	FB_STR_TMPDESC *dsc;
	FB_LIST *list;
	FB_STR_TMPDESC *tb;

#ifdef FB_STR_TMPDESC_PER_THREAD
	FB_STRTMPCTX *ctx = (FB_STRTMPCTX *)fb_TlsGetCtx( FB_TLSKEY_STRTMP,
	                                                  sizeof( FB_STRTMPCTX ), NULL );
	if( ctx == NULL )
		return NULL;
	list = &ctx->list;
	tb = ctx->tb;
#else
	list = &tmpdsList;
	tb = fb_tmpdsTB;
#endif

	if( (list->fhead == NULL) && (list->head == NULL) )
		fb_hListInit( list, tb,
		              sizeof(FB_STR_TMPDESC), FB_STR_TMPDESCRIPTORS );

	dsc = (FB_STR_TMPDESC *)fb_hListAllocElem( list );
	if( dsc == NULL )
		return NULL;

	/*  */
	dsc->desc.data = NULL;
	dsc->desc.len  = 0;
	dsc->desc.size = 0;

	return &dsc->desc;
}

static void fb_hStrFreeTmpDesc( FB_LIST *list, FB_STR_TMPDESC *dsc )
{
	fb_hListFreeElem( list,  &dsc->elem );

	/*  */
	dsc->desc.data = NULL;
	dsc->desc.len  = 0;
	dsc->desc.size = 0;
}

FBCALL int fb_hStrDelTempDesc( FBSTRING *str )
{
	FB_STR_TMPDESC *item =
	    (FB_STR_TMPDESC*) ( (char*)str - offsetof( FB_STR_TMPDESC, desc ) );
	FB_LIST *list;
	FB_STR_TMPDESC *tb;

#ifdef FB_STR_TMPDESC_PER_THREAD
	/* peek, don't allocate: a thread without a pool owns no temp descriptor */
	FB_STRTMPCTX *ctx = (FB_STRTMPCTX *)fb_TlsPeekCtx( FB_TLSKEY_STRTMP );
	if( ctx == NULL )
		return -1;
	list = &ctx->list;
	tb = ctx->tb;
#else
	list = &tmpdsList;
	tb = fb_tmpdsTB;
#endif

	/* is this really a temp descriptor (of this thread)? */
	if( (item < tb+0) ||
		(item > tb+FB_STR_TMPDESCRIPTORS-1) )
		return -1;

	fb_hStrFreeTmpDesc( list, item );
	return 0;
}

/**********
** internal helper routines
**********/

/* alloc every 32-bytes */
#define hStrRoundSize( size ) (((size) + 31) & ~31)

FBCALL FBSTRING *fb_hStrAlloc( FBSTRING *str, ssize_t size )
{
	ssize_t newsize = hStrRoundSize( size );

	str->data = (char *)malloc( newsize + 1 );
	/* failed? try the original request */
	if( str->data == NULL )
	{
		str->data = (char *)malloc( size + 1 );
		if( str->data == NULL )
		{
			str->len = str->size = 0;
			return NULL;
		}

		newsize = size;
	}

	str->size = newsize;
	str->len = size;

	return str;
}

FBCALL FBSTRING *fb_hStrRealloc( FBSTRING *str, ssize_t size, int preserve )
{
	ssize_t newsize = hStrRoundSize( size );
	/* plus 12.5% more */
	newsize += (newsize >> 3);

	if( (str->data == NULL) ||
		(size > str->size) ||
		( !preserve && (newsize < (str->size - (str->size >> 3)))) )
	{
		if( preserve == FB_FALSE )
		{
			fb_StrDelete( str );

			str->data = (char *)malloc( newsize + 1 );
			/* failed? try the original request */
			if( str->data == NULL )
			{
				str->data = (char *)malloc( size + 1 );
				newsize = size;
			}
		}
		else
		{
			char *newbuffer;
			newbuffer = (char *)realloc( str->data, newsize + 1 );

			/* failed? try the original request */
			if( newbuffer == NULL )
			{
				newsize = size;
				newbuffer = (char *)realloc( str->data, newsize + 1 );
				if( newbuffer == NULL )
				{
					return NULL;
				}
			}
			str->data = newbuffer;
		}

		if( str->data == NULL )
		{
			str->len = str->size = 0;
			return NULL;
		}

		str->size = newsize;
	}

	fb_hStrSetLength( str, size );

	return str;
}

FBCALL FBSTRING *fb_hStrAllocTemp_NoLock( FBSTRING *str, ssize_t size )
{
	int try_alloc = str==NULL;

	if( try_alloc )
	{
		str = fb_hStrAllocTempDesc( );
		if( str==NULL )
			return NULL;
	}

	if( fb_hStrRealloc( str, size, FB_FALSE ) == NULL )
	{
		if( try_alloc )
			fb_hStrDelTempDesc( str );
		return NULL;
	}
	else
		str->len |= FB_TEMPSTRBIT;

	return str;
}

FBCALL FBSTRING *fb_hStrAllocTemp( FBSTRING *str, ssize_t size )
{
	FBSTRING *res;

	FB_STRLOCK( );

	res = fb_hStrAllocTemp_NoLock( str, size );

	FB_STRUNLOCK( );

	return res;
}

FBCALL int fb_hStrDelTemp_NoLock( FBSTRING *str )
{
	if( str == NULL )
		return -1;

	/* is it really a temp? */
	if( FB_ISTEMP( str ) )
		fb_StrDelete( str );

	/* del descriptor (must be done by last as it will be cleared) */
	return fb_hStrDelTempDesc( str );
}

FBCALL int fb_hStrDelTemp( FBSTRING *str )
{
	int res;

	FB_STRLOCK( );

	res = fb_hStrDelTemp_NoLock( str );

	FB_STRUNLOCK( );

	return res;
}

FBCALL void fb_hStrCopy( char *dst, const char *src, ssize_t bytes )
{
	if( (src != NULL) && (bytes > 0) )
	{
		dst = (char *) FB_MEMCPYX( dst, src, bytes );
	}

	/* add the null-term */
	*dst = 0;
}

FBCALL void fb_hStrCopyN( char *dst, const char *src, ssize_t bytes )
{
	if( (src != NULL) && (bytes > 0) )
	{
		dst = (char *) FB_MEMCPYX( dst, src, bytes );
	}
}
