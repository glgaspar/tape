const decode = (element) =>
    new TextDecoder().decode(Uint8Array.from(atob(element.textContent), (c) => c.charCodeAt(0)));

const cast = decode(document.getElementById('cast'));
const name = decode(document.getElementById('name'));
document.title = name;
document.querySelector('h1').textContent = name;

const player = AsciinemaPlayer.create({ data: cast }, document.getElementById('player'), { fit: 'width', poster: 'npt:0:01' });

const items = [...document.querySelectorAll('[data-time]')];
items.sort((a, b) => a.dataset.time - b.dataset.time);

for (const item of items) {
    const time = Number(item.dataset.time);
    const section = document.createElement('section');
    const button = document.createElement('button');
    button.textContent = `${Math.floor(time / 60)}:${String(time % 60).padStart(2, '0')}`;
    button.onclick = () => {
        player.seek(time);
        window.scrollTo(0, 0);
    };
    section.append(button);
    document.body.append(section);

    if (item.dataset.kind === 'png') {
        const image = document.createElement('img');
        image.src = 'data:image/png;base64,' + item.textContent;
        section.append(image);
    } else {
        const note = document.createElement('p');
        note.textContent = decode(item);
        const still = document.createElement('div');
        still.className = 'still';
        section.append(note, still);
        // Names are whole seconds, so one second later is always after the note.
        AsciinemaPlayer.create({ data: cast }, still, { fit: 'width', controls: false, poster: `npt:${time + 1}` });
    }
}
