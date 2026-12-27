// Render only the host window already selected by DesktopHosts. PendingIntent
// identity includes a fresh action token, so stale rows cannot target a new task
// occupying the same position. Content-free states carry no task actions.
package com.qinghui.tasks.flutter

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.net.Uri
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

internal class DesktopRenderer(private val c: Context,private val id:Int,private val host:JSONObject) {
    private val pkg=c.packageName
    private val card=RemoteViews(pkg,R.layout.desk_card)
    private val config=host.optJSONObject("frame") ?: JSONObject()
    private val kind=host.getString("kind")
    private val options=AppWidgetManager.getInstance(c).getAppWidgetOptions(id)
    private val portrait=c.resources.configuration.orientation!=Configuration.ORIENTATION_LANDSCAPE
    private val height=options.getInt(if(portrait) AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT else AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT)
        .takeIf { it>0 } ?: if(kind=="fiveDays"||kind=="monthAgenda") 270 else 125
    private val width=options.getInt(if(portrait) AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH else AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH)
        .takeIf { it>0 } ?: 250
    private val system=c.resources.configuration
    private val dark=when(config.optString("theme")) {
        "dark" -> true
        "light" -> false
        else -> system.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
    }
    private val ink=if(dark) Color.rgb(231,235,245) else Color.rgb(24,32,51)
    private val surface=if(dark) Color.rgb(23,27,36) else Color.WHITE
    private val accent=config.optLong("accent",c.getColor(R.color.widget_primary).toLong()).toInt().let {
        if(!dark) it else Color.rgb((Color.red(it)+255)/2,(Color.green(it)+255)/2,(Color.blue(it)+255)/2)
    }
    private val opacity=config.optInt("opacity",100)
    private val font=when(config.optString("font")) {"small" -> 12f; "large" -> 17f; else -> 14f}
    private val space=if(config.optBoolean("compact")) 28 else 34
    private val pending=DesktopHosts.pending(c,host)
    private val rowHeight:Int get()=window?.optJSONObject("layout")?.optInt("rowHeight")?.takeIf { it>0 }
        ?:maxOf(space,(font*system.fontScale*1.55).toInt())
    private val dp=c.resources.displayMetrics.density
    private var window: JSONObject?=null

    private fun tap(target:String,row:JSONObject?=null,date:String?=null):PendingIntent {
        val payload=JSONObject().put("key",host.getString("key")).put("guard",host.optString("guard")).put("target",target)
        if(target=="edit" && host.has("identifyId")) payload.put("identifyId",host.optString("identifyId"))
        val check=target=="check"
        if(row!=null) for (field in listOf("taskId","occurrenceDate","definitionKey","version")) {
            if(row.has(field))payload.put(field,row.get(field))
        }
        if(date!=null)payload.put("date",date)
        window?.let { payload.put("until",it.optLong("until")).put("offset",it.optInt("offset")) }
        val intent=Intent(c,if(check)DesktopEvents::class.java else MainActivity::class.java).apply {
            action=if(check)DesktopHosts.CHECK else DesktopHosts.OPEN
            data=Uri.parse("qinghui-desktop://card/$id/${UUID.randomUUID()}")
            putExtra("desk",payload.toString())
            putExtra("id",id)
            if(!check)flags=Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        return if(check) PendingIntent.getBroadcast(c,0,intent,PendingIntent.FLAG_IMMUTABLE)
            else PendingIntent.getActivity(c,0,intent,PendingIntent.FLAG_IMMUTABLE)
    }
    private fun text(value:String,color:Int=ink,size:Float=font,action:PendingIntent?=null,cell:Boolean=false):RemoteViews {
        val v=RemoteViews(pkg,if(cell)R.layout.desk_cell else R.layout.desk_text)
        v.setTextViewText(R.id.desk_text,value)
        v.setTextColor(R.id.desk_text,color)
        val calendarCell=cell && kind=="monthAgenda"
        v.setTextViewTextSize(R.id.desk_text,if(calendarCell)TypedValue.COMPLEX_UNIT_DIP else TypedValue.COMPLEX_UNIT_SP,size)
        if(calendarCell)v.setViewPadding(R.id.desk_text,0,0,0,0)
        if(action!=null)v.setOnClickPendingIntent(R.id.desk_text,action)
        if(opacity<75)v.setInt(R.id.desk_text,"setBackgroundColor",surface)
        return v
    }
    private fun add(view:RemoteViews){card.addView(R.id.desk_card,view)}
    private fun band(cells:List<RemoteViews>){
        val line=RemoteViews(pkg,R.layout.desk_band)
        cells.forEach{line.addView(R.id.desk_band,it)}
        add(line)
    }
    private fun row(title:String,detail:String,action:PendingIntent,task:JSONObject?=null,plus:Boolean=false){
        val line=RemoteViews(pkg,R.layout.desk_row)
        val header=task==null
        val waiting=task!=null && DesktopHosts.rowKey(task) in pending
        val check=task?.optBoolean("canCheck")==true && !waiting
        val done=task?.optBoolean("complete")==true
        val pad=((rowHeight-25*system.fontScale).coerceAtLeast(0f)*dp/2).toInt()
        line.setViewPadding(R.id.desk_line,0,pad,0,pad)
        line.setOnClickPendingIntent(R.id.desk_line,if(waiting)tap("retry",task) else action)
        line.setViewVisibility(R.id.desk_check,if(header)View.GONE else View.VISIBLE)
        line.setTextColor(R.id.desk_check,accent)
        line.setTextViewText(R.id.desk_check,when {check -> "○";done->"✓";else->"·"})
        if(check){
            line.setContentDescription(R.id.desk_check,"完成$title")
            line.setOnClickPendingIntent(R.id.desk_check,tap("check",task))
        }
        line.setTextViewText(R.id.desk_title,title)
        line.setTextColor(R.id.desk_title,if(header)accent else ink)
        line.setTextViewTextSize(R.id.desk_title,TypedValue.COMPLEX_UNIT_SP,if(header)font+1 else font)
        line.setTextViewText(R.id.desk_detail,if(waiting)"打开确认" else detail)
        line.setTextColor(R.id.desk_detail,ink)
        line.setViewVisibility(R.id.desk_plus,if(plus)View.VISIBLE else View.GONE)
        if(plus){
            line.setContentDescription(R.id.desk_plus,window?.optString("addLabel","快速添加"))
            line.setTextColor(R.id.desk_plus,accent)
            line.setOnClickPendingIntent(R.id.desk_plus,tap("add"))
        }
        if(opacity<75)line.setInt(R.id.desk_line,"setBackgroundColor",surface)
        add(line)
    }

    fun render(w:JSONObject?,identifying:Boolean):RemoteViews {
        window=w
        card.removeAllViews(R.id.desk_card)
        val hidden=identifying||w==null
        val alpha=if(hidden)255 else opacity.coerceIn(0,100)*255/100
        // A small stretched backing avoids reflective drawable mutation on older launchers.
        val backing=Bitmap.createBitmap(width.coerceIn(64,512),height.coerceIn(64,512),Bitmap.Config.ARGB_8888)
        Canvas(backing).drawRoundRect(0f,0f,backing.width.toFloat(),backing.height.toFloat(),18f,18f,
            Paint(Paint.ANTI_ALIAS_FLAG).apply { color=(surface and 0xffffff) or (alpha shl 24) })
        card.setImageViewBitmap(R.id.desk_background,backing)
        val open=tap(if(hidden)"edit" else "open")
        card.setOnClickPendingIntent(R.id.desk_card,open)
        if(identifying){add(text("小组件 · "+host.optString("number"),accent,font+3,open));return card}
        if(w==null){
            val label=when{
                config.optBoolean("invalid")->"来源不可用 · 重新选择"
                config.optBoolean("unbound")||!config.has("windows")->"点此设置 "+host.optString("number")
                else->"打开清辉更新"
            }
            add(text(label,ink,font,open))
            return card
        }
        val count=w.optInt("total")
        val title=w.optString("title")
        val rows=w.optJSONArray("rows") ?: JSONArray()
        val days=w.optJSONArray("days") ?: JSONArray()
        if(config.optBoolean("private")){
            add(text(title,accent,font,open));add(text("$count 项",ink,font+7,open));add(text(w.optString("date"),ink,11f,open));return card
        }
        when(kind){
            "assistant","quickAdd" -> {
                add(text(if(kind=="assistant")"✧" else "＋",accent,font+13,open))
                add(text(title,ink,font,open))
                if(w.has("target"))add(text(w.getString("target"),accent,font-2,open))
                return card
            }
            "dayProgress" -> {
                val done=w.optInt("done")
                val total=done+count
                if(height>=105 && system.fontScale<1.6f){
                    val bitmap=Bitmap.createBitmap(128,128,Bitmap.Config.ARGB_8888)
                    val canvas=Canvas(bitmap)
                    val paint=Paint(Paint.ANTI_ALIAS_FLAG).apply{style=Paint.Style.STROKE;strokeWidth=12f;color=accent;this.alpha=42}
                    canvas.drawCircle(64f,64f,56f,paint)
                    paint.alpha=255
                    if(total>0) canvas.drawArc(8f,8f,120f,120f,-90f,360f*done/total,false,paint)
                    val ring=RemoteViews(pkg,R.layout.desk_ring)
                    ring.setImageViewBitmap(R.id.desk_ring,bitmap)
                    add(ring)
                }
                add(text(if(total==0)"暂无安排" else "已完成 $done/$total",ink,font,open))
                return card
            }
            "nextTask" -> {
                val t=rows.optJSONObject(0)
                if(t==null)add(text("近期没有定时安排",ink,font,open))
                else{
                    val task=tap("task",t)
                    card.setOnClickPendingIntent(R.id.desk_card,task)
                    add(text(t.optString("detail"),accent,font,task));add(text(t.getString("title"),ink,font+2,task))
                }
                return card
            }
        }
        val layout=w.optJSONObject("layout")
        val header=config.optBoolean("header",true)
        val plus=config.optBoolean("add")
        var available=height-20
        if(header||plus){
            row(if(header)title else "",if(header&&kind!="monthAgenda"&&kind!="fiveDays")"$count" else "",open,plus=plus)
            available-=rowHeight
        }
        if(kind=="monthAgenda"&&days.length()>0){
            val offset=days.getJSONObject(0).getInt("week")-1
            val lines=(offset+days.length()+6)/7
            val size=layout?.optInt("calendarFont")?.toFloat() ?: ((available/(lines+1)-3)/1.35f).coerceIn(6f,12f)
            band("一二三四五六日".map{text(it.toString(),ink,size,open,true)})
            repeat(lines){ r->
                band((0..6).map{ col->
                    val d=days.optJSONObject(r*7+col-offset)
                    if(d==null)text("",cell=true)
                    else{
                        val today=w.optString("date")==d.getString("date")
                        val value=d.optString("day")+if(d.optInt("count")>0)"·" else ""
                        text(value,if(today)surface else ink,size,tap("date",date=d.getString("date")),true).apply{
                            if(today)setInt(R.id.desk_text,"setBackgroundColor",accent)
                        }
                    }
                })
            }
            available-=(layout?.optInt("cellHeight") ?: (size*1.35f+3).toInt())*(lines+1)
        }else if(kind=="fiveDays"&&days.length()==5){
            val dates=(0..4).map{days.getJSONObject(it)}
            band(dates.map{d->text(d.optString("label",d.optString("day"))+"\n"+d.optString("count")+"项",accent,12f,tap("date",date=d.getString("date")),true)})
            available-=(40*system.fontScale).toInt()
            val max=layout?.optInt("weekLimit") ?: minOf(4,((available-22)/(36*system.fontScale)).toInt())
            if(max>0){
                repeat(max){i->band(dates.map{d->
                    val t=d.getJSONArray("items").optJSONObject(i)
                    if(t==null)text("",cell=true)
                    else {
                        val overlap=t.optBoolean("overlap")
                        val label=(if(overlap)"! " else "")+t.getString("title")+"\n"+t.optString("detail")
                        text(label,if(overlap)accent else ink,if(config.optBoolean("compact"))9f else 11f,tap("task",t,d.getString("date")),true)
                    }
                })}
                band(dates.map{d->val n=d.getInt("count")-max;text(if(n>0)"+$n" else "",accent,11f,tap("date",date=d.getString("date")),true)})
                return card
            }
        }
        val total=w.optInt("count")
        val limit=layout?.optInt("limit") ?: maxOf(0,(available-if(total*rowHeight>available)22 else 0)/rowHeight)
        val visible=minOf(limit,rows.length())
        repeat(visible){i->
            val t=rows.getJSONObject(i)
            row(t.getString("title"),t.optString("detail"),tap("task",t),t)
        }
        val more=if(kind=="monthAgenda"||kind=="fiveDays")tap("date",date=w.getString("date")) else open
        if(total>visible&&available-visible*rowHeight>=12)add(text("还有 ${total-visible} 项",accent,12f,more))
        else if(total==0&&available>=22)add(text("暂无待办",ink,12f,open))
        return card
    }
}
