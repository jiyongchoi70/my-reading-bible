from PIL import Image, ImageDraw, ImageFont
import os

def create_emoji_png(emoji, output_path, size=512, background_color=(255, 255, 255, 0)):
    img = Image.new('RGBA', (size, size), background_color)
    
    try:
        font = ImageFont.truetype("seguiemj.ttf", int(size * 0.8))
    except:
        try:
            font = ImageFont.truetype("C:/Windows/Fonts/seguiemj.ttf", int(size * 0.8))
        except:
            try:
                font = ImageFont.truetype("C:/Windows/Fonts/NotoColorEmoji.ttf", int(size * 0.8))
            except:
                font = ImageFont.load_default()
    
    draw = ImageDraw.Draw(img)
    
    bbox = draw.textbbox((0, 0), emoji, font=font)
    text_width = bbox[2] - bbox[0]
    text_height = bbox[3] - bbox[1]
    
    x = (size - text_width) / 2 - bbox[0]
    y = (size - text_height) / 2 - bbox[1]
    
    draw.text((x, y), emoji, font=font, embedded_color=True)
    
    img.save(output_path, 'PNG')
    print(f"이모지 PNG 파일이 생성되었습니다: {output_path}")

if __name__ == "__main__":
    emoji = "🎉"
    output_dir = "assets"
    
    if not os.path.exists(output_dir):
        os.makedirs(output_dir)
    
    output_path = os.path.join(output_dir, "celebration_emoji.png")
    create_emoji_png(emoji, output_path, size=512)
    
    print(f"\n생성 완료!")
    print(f"파일 위치: {os.path.abspath(output_path)}")
