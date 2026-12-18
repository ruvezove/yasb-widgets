.pragma library

const labels = {
    0:"Ясно",1:"Преимущественно ясно",2:"Переменная облачность",3:"Пасмурно",
    45:"Туман",48:"Изморозь и туман",51:"Слабая морось",53:"Морось",55:"Сильная морось",
    56:"Ледяная морось",57:"Сильная ледяная морось",61:"Небольшой дождь",63:"Дождь",
    65:"Сильный дождь",66:"Ледяной дождь",67:"Сильный ледяной дождь",
    71:"Небольшой снег",73:"Снег",75:"Сильный снег",77:"Снежные зёрна",
    80:"Небольшой ливень",81:"Ливень",82:"Сильный ливень",85:"Снегопад",86:"Сильный снегопад",
    95:"Гроза",96:"Гроза с градом",99:"Сильная гроза с градом"
}
const icons={
    sunny:"Ясно",clear:"Ясно",cloudy:"Облачно",foggy:"Туман",
    drizzle:"Морось",rainy:"Дождь",snowy:"Снег",thunderstorm:"Гроза"
}
function condition(code, icon) {
    const image=String(icon || "").replace(/(?:[-_ ]?(?:day|night))$/i, "")
    const number=typeof code === "number" && Number.isInteger(code) ? code
        : typeof code === "string" && /^[0-9]{1,2}$/.test(code.trim()) ? Number(code.trim()) : -1
    return labels[number] ?? icons[image] ?? "Погода неизвестна"
}
function error(value, searching) {
    if (!value) return ""
    const http=/\bHTTP\s+(\d{3})\b/i.exec(value)
    if (http) return (searching ? "Поиск города недоступен" : "Прогноз недоступен") + " (HTTP " + http[1] + ")."
    if (/connect|network|timed out/i.test(value)) return "Не удалось подключиться к Open-Meteo."
    return searching ? "Не удалось найти город. Попробуй ещё раз." : "Не удалось получить прогноз. Попробуй обновить."
}
