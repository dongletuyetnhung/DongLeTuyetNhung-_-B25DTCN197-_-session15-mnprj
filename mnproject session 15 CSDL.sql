create database social_network;
use social_network;

create table users (
    user_id int primary key auto_increment,
    username varchar(50) not null unique,
    password varchar(255) not null,
    email varchar(100) not null unique,
    created_at datetime default current_timestamp
) engine = innodb;

create table posts (
    post_id int primary key auto_increment,
    user_id int not null,
    content text not null,
    like_count int default 0,
    comment_count int default 0,
    created_at datetime default current_timestamp,

    foreign key (user_id)
    references users(user_id)
) engine = innodb;

create table comments (
    comment_id int primary key auto_increment,
    post_id int not null,
    user_id int not null,
    content text not null,
    created_at datetime default current_timestamp,

    foreign key (post_id)
    references posts(post_id)
    on delete cascade,

    foreign key (user_id)
    references users(user_id)
) engine = innodb;

create table likes (
    like_id int primary key auto_increment,
    user_id int not null,
    post_id int not null,
    created_at datetime default current_timestamp,

    unique(user_id, post_id),

    foreign key (user_id)
    references users(user_id),

    foreign key (post_id)
    references posts(post_id)
    on delete cascade
) engine = innodb;

create table friends (
    friendship_id int primary key auto_increment,
    user_id int not null,
    friend_id int not null,
    status varchar(20)
    check(status in ('pending', 'accepted')),
    created_at datetime default current_timestamp,

    foreign key (user_id)
    references users(user_id),

    foreign key (friend_id)
    references users(user_id),

    check(user_id != friend_id)
) engine = innodb;

create table post_logs (
    log_id int primary key auto_increment,
    post_id int,
    post_content text,
    deleted_at datetime default current_timestamp
) engine = innodb;

create unique index idx_unique_friendship
on friends(
    (least(user_id, friend_id)),
    (greatest(user_id, friend_id))
);

alter table posts
add fulltext(content);

insert into users(username, password, email)
values
('alice', sha2('123',256), 'alice@gmail.com'),
('bob', sha2('123',256), 'bob@gmail.com'),
('charlie', sha2('123',256), 'charlie@gmail.com');

insert into posts(user_id, content)
values
(1, 'Hello everyone'),
(2, 'Learning MySQL Trigger'),
(3, 'Today is beautiful');

insert into comments(post_id, user_id, content)
values
(1,1,'Great post'),
(1,2,'Very useful'),
(2,3,'Nice article');

insert into likes(user_id, post_id)
values
(1,2),
(2,1),
(3,1);

update posts
set like_count = (
    select count(*)
    from likes
    where likes.post_id = posts.post_id
);

update posts
set comment_count = (
    select count(*)
    from comments
    where comments.post_id = posts.post_id
);

insert into friends(user_id, friend_id, status)
values
(1,2,'accepted'),
(2,3,'pending');

create view view_user_info
as
select
    user_id,
    username,
    email,
    created_at
from users;

delimiter //

create procedure sp_add_user(
    in p_username varchar(50),
    in p_password varchar(255),
    in p_email varchar(100)
)
begin

    if exists(
        select 1
        from users
        where username = p_username
    ) then

        select 'Username already exists' as message;

    elseif exists(
        select 1
        from users
        where email = p_email
    ) then

        select 'Email already exists' as message;

    else

        insert into users(
            username,
            password,
            email
        )
        values(
            p_username,
            sha2(p_password,256),
            p_email
        );

        select 'Register success' as message;

    end if;

end //

delimiter ;

delimiter //

create procedure sp_add_post(
    in p_user_id int,
    in p_content text
)
begin

    insert into posts(
        user_id,
        content
    )
    values(
        p_user_id,
        p_content
    );

end //

delimiter ;

delimiter //

create procedure sp_accept_friend(
    in p_user_id int,
    in p_friend_id int
)
begin

    update friends
    set status = 'accepted'
    where user_id = p_user_id
    and friend_id = p_friend_id;

end //

delimiter ;

delimiter //

create procedure sp_cancel_friend(
    in p_user_id int,
    in p_friend_id int
)
begin

    delete from friends
    where user_id = p_user_id
    and friend_id = p_friend_id;

end //

delimiter ;

delimiter //

create procedure sp_user_activity_report()
begin

    select
        u.user_id,
        u.username,

        count(distinct p.post_id) as total_posts,
        count(distinct l.like_id) as total_likes,
        count(distinct c.comment_id) as total_comments

    from users u

    left join posts p
        on u.user_id = p.user_id

    left join likes l
        on u.user_id = l.user_id

    left join comments c
        on u.user_id = c.user_id

    group by
        u.user_id,
        u.username;

end //

delimiter ;

delimiter //

create procedure sp_friend_suggestions(
    in p_user_id int
)
begin

    with mutual_friends as (

        select
            f2.friend_id as suggested_friend,
            count(*) as mutual_count

        from friends f1

        join friends f2
            on f1.friend_id = f2.user_id

        where f1.user_id = p_user_id
        and f2.friend_id != p_user_id

        and f2.friend_id not in (
            select friend_id
            from friends
            where user_id = p_user_id
        )

        group by f2.friend_id
    )

    select
        u.user_id,
        u.username,
        mf.mutual_count

    from mutual_friends mf

    join users u
        on mf.suggested_friend = u.user_id;

end //

delimiter ;

delimiter //

create procedure sp_delete_user(
    in p_user_id int
)
begin

    declare exit handler for sqlexception
    begin
        rollback;
    end;

    start transaction;

    delete from likes
    where user_id = p_user_id;

    delete from comments
    where user_id = p_user_id;

    delete from friends
    where user_id = p_user_id
    or friend_id = p_user_id;

    delete from posts
    where user_id = p_user_id;

    delete from users
    where user_id = p_user_id;

    commit;

end //

delimiter ;

delimiter //

create trigger tg_after_like_insert
after insert on likes
for each row
begin

    update posts
    set like_count = like_count + 1
    where post_id = new.post_id;

end //

delimiter ;

delimiter //

create trigger tg_after_like_delete
after delete on likes
for each row
begin

    update posts
    set like_count =
        case
            when like_count > 0
            then like_count - 1
            else 0
        end
    where post_id = old.post_id;

end //

delimiter ;

delimiter //

create trigger tg_after_comment_insert
after insert on comments
for each row
begin

    update posts
    set comment_count = comment_count + 1
    where post_id = new.post_id;

end //

delimiter ;

delimiter //

create trigger tg_after_comment_delete
after delete on comments
for each row
begin

    update posts
    set comment_count =
        case
            when comment_count > 0
            then comment_count - 1
            else 0
        end
    where post_id = old.post_id;

end //

delimiter ;

delimiter //

create trigger tg_before_friend_insert
before insert on friends
for each row
begin

    if new.user_id = new.friend_id then

        signal sqlstate '45000'
        set message_text = 'Cannot add yourself';

    end if;

    if exists(
        select 1
        from friends
        where user_id = new.friend_id
        and friend_id = new.user_id
    ) then

        signal sqlstate '45000'
        set message_text = 'Reverse friendship already exists';

    end if;

end //

delimiter ;

delimiter //

create trigger tg_after_post_delete
after delete on posts
for each row
begin

    insert into post_logs(
        post_id,
        post_content
    )
    values(
        old.post_id,
        old.content
    );

end //

delimiter ;

select * from view_user_info;

call sp_add_user(
    'david',
    '123',
    'david@gmail.com'
);

call sp_add_post(
    1,
    'My first social network post'
);

insert into likes(user_id, post_id)
values(1,3);

delete from likes
where user_id = 1
and post_id = 3;

insert into comments(
    post_id,
    user_id,
    content
)
values(
    3,
    2,
    'Excellent'
);

delete from comments
where comment_id = 4;

call sp_user_activity_report();

call sp_friend_suggestions(1);

insert into friends(
    user_id,
    friend_id,
    status
)
values(
    1,
    1,
    'pending'
);

insert into friends(
    user_id,
    friend_id,
    status
)
values(
    2,
    1,
    'pending'
);

call sp_accept_friend(2,3);

call sp_cancel_friend(2,3);

delete from posts
where post_id = 2;

select * from post_logs;

call sp_delete_user(1);

select * from users;
select * from posts;
select * from comments;
select * from likes;
select * from friends;