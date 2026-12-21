package com.example.rally_mobile

import java.nio.ByteBuffer
import kotlin.math.*

// Fixed camera. Use the decoder's luma plane, never player or wrist coordinates.
internal class ShuttleTracker {
    private data class Dot(val time: Long, val x: Int, val y: Int, val score: Int)
    private data class Path(val dots: List<Dot>, val quality: Double)
    private var paths = emptyList<Path>()
    private val output = mutableListOf<List<Number>>()
    private var last = -1L
    private var serial = 0L
    private val tails = mutableMapOf<Long, Dot>()
    private val assigned = mutableMapOf<Dot, Long>()
    private var older = IntArray(0)
    private var prev = IntArray(0)
    private var cur = IntArray(0)
    private var count = 0
    private var width = 0
    private var height = 0

    fun take(): List<List<Number>> = output.toList().also { output.clear() }

    fun feed(ms: Long, src: ByteBuffer, offset: Int, stride: Int, step: Int, w: Int, h: Int) {
        if (last >= 0 && ms-last < 30) return
        val scale = min(1.0, 800.0/max(w,h))
        val nx = (w*scale).roundToInt()
        val ny = (h*scale).roundToInt()
        if (min(nx,ny)<32) return
        if (nx!=width || ny!=height || ms-last>100) {
            width=nx; height=ny
            older=IntArray(nx*ny); prev=IntArray(nx*ny); cur=IntArray(nx*ny)
            count=0; paths=emptyList(); tails.clear(); assigned.clear()
        }
        val cols=IntArray(nx) { (it*w/nx)*step }
        for (y in 0 until ny) {
            val row=offset+(y*h/ny)*stride
            for (x in 0 until nx) cur[y*nx+x]=src.get(row+cols[x]).toInt() and 255
        }
        if (count>=2) detect(last)
        val tmp=older; older=prev; prev=cur; cur=tmp
        last=ms; count++
    }

    private fun detect(ms: Long) {
        val w=width
        val peaks=mutableListOf<Dot>()
        for(y in 9 until height-9) for(x in 9 until w-9) {
            val i=y*w+x
            val v=prev[i]
            if(v<128) continue
            val delta=v-max(older[i],cur[i])
            if(delta<24 || abs(older[i]-cur[i])>30) continue
            if(v<prev[i-1] || v<prev[i+1] || v<prev[i-w] || v<prev[i+w]) continue
            if(maxOf(prev[i-1],prev[i+1],prev[i-w],prev[i+w])<v-65) continue
            // A racket rim often has only a thin bright arc, not a filled centre.
            var filled=0
            for (dy in -1..1) for(dx in -1..1) {
                val j=i+dy*w+dx
                if(prev[j]-max(older[j],cur[j])>=17) filled++
            }
            if(filled<6) continue
            // Allow narrow motion blur and a few bright background edges.
            var changed=0
            var dark=0
            var contrast=0
            for (dy in -9..9 step 3) for (dx in -9..9 step 3) {
                if(abs(dy)<6 && abs(dx)<6) continue
                val j=i+dy*w+dx
                if(abs(prev[j]-older[j])>22 || abs(prev[j]-cur[j])>22) changed++
                val diff=v-prev[j]
                if(diff>=16) dark++
                contrast+=diff
            }
            if(changed>6 || dark<32 || contrast<1100) continue
            // Background before and after the object should be similar.
            var unstable=0
            for(dy in -5..5 step 2) for(dx in -5..5 step 2){
                val j=i+dy*w+dx
                if(abs(older[j]-cur[j])>20) unstable++
            }
            if(unstable>8) continue
            peaks.add(Dot(ms,x,y,contrast/40+delta-3*changed))
            if(peaks.size>300) { paths=emptyList(); return }
        }
        val dots=mutableListOf<Dot>()
        for(p in peaks.sortedByDescending { it.score }) {
            if(dots.none { abs(it.x-p.x)<6 && abs(it.y-p.y)<6 }) dots.add(p)
            if(dots.size==16) break
        }
        val next=mutableListOf<Path>()
        // Keep a hypothesis across one missed observation, without inventing a point.
        for(path in paths) if(path.dots.size>=2 && ms-path.dots.last().time<=48)
            next.add(Path(path.dots,path.quality*.7))
        for(p in dots) {
            next.add(Path(listOf(p),p.score.toDouble()))
            for(path in paths) {
                val a=path.dots.last()
                val dt=(p.time-a.time).toDouble()
                val dx=p.x-a.x; val dy=p.y-a.y
                val dist=hypot(dx.toDouble(),dy.toDouble())
                if(dt !in 1.0..100.0 || dist<1.5 || dist>dt*2.5) continue
                var error=0.0
                if(path.dots.size>=2) {
                    val b=path.dots[path.dots.size-2]
                    val ratio=dt/(a.time-b.time)
                    error=hypot(dx-(a.x-b.x)*ratio, dy-(a.y-b.y)*ratio)
                    if(error>(3.0+dist*.25)*max(1.0,ratio*.8)) continue
                }
                next.add(Path((path.dots+p).takeLast(6),path.quality*.8+p.score-error*4))
            }
        }
        paths=next.sortedByDescending { it.quality }.take(64)
        // A bright neighbouring shuttle must not suppress a simultaneous flight.
        tails.entries.removeAll { ms-it.value.time>100 }
        assigned.keys.removeAll { ms-it.time>600 }
        for (path in paths) {
            val dotsInPath=path.dots
            val a=dotsInPath.first()
            val b=dotsInPath.last()
            if (b.time!=ms || b in assigned || dotsInPath.size<4) continue
            val owners=dotsInPath.mapNotNull { assigned[it] }.distinct()
            if (owners.size>1) continue
            val owner=owners.firstOrNull()
            if (owner!=null) {
                val tail=tails[owner] ?: continue
                if (tail.time==ms || tail !in dotsInPath) continue
            } else {
                val span=hypot((b.x-a.x).toDouble(),(b.y-a.y).toDouble())
                if (span < (if(dotsInPath.size>=5) 29 else 46)) continue
            }
            val id=owner ?: ++serial
            for (p in dotsInPath) {
                if (p.time <= (tails[id]?.time ?: -1L)) continue
                output.add(listOf(p.time,(p.x+.5)/width,(p.y+.5)/height,if(id in tails) 0 else 1,id))
                assigned[p]=id
                tails[id]=p
            }
        }
    }
}
