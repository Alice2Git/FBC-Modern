'' O procedură generică nu e un tip.
''
'' See readme.txt: this file is compiled for five targets and the output is
'' diffed against the checked-in goldens under r/.

function M( of T )( byval x as T ) as T
	return x
end function

namespace N
	function H( of T )( byval x as T ) as T
		return x
	end function
end namespace

#print === in locul unui tip ===
dim a as M( of short )
dim b as N.H( of short )

#print === TYPEOF cere un apel intreg ===
dim c as typeof( M( of short ) )
dim d as typeof( N.H( of short ) )
